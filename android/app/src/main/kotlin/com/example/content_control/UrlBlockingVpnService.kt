package com.example.content_control

import android.content.Intent
import android.net.VpnService
import android.os.ParcelFileDescriptor
import android.util.Log
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.InetSocketAddress
import java.nio.ByteBuffer
import java.nio.channels.DatagramChannel
import java.util.concurrent.atomic.AtomicBoolean

class UrlBlockingVpnService : VpnService() {
    
    companion object {
        private const val TAG = "UrlBlockingVpnService"
        private var vpnInterface: ParcelFileDescriptor? = null
        private val isRunning = AtomicBoolean(false)
        private val blockedDomains = mutableSetOf<String>()
        
        fun addBlockedDomain(domain: String) {
            blockedDomains.add(domain.lowercase())
            Log.d(TAG, "Added blocked domain: $domain")
        }
        
        fun removeBlockedDomain(domain: String) {
            blockedDomains.remove(domain.lowercase())
            Log.d(TAG, "Removed blocked domain: $domain")
        }
        
        fun isDomainBlocked(domain: String): Boolean {
            return blockedDomains.contains(domain.lowercase())
        }
        
        fun getBlockedDomains(): Set<String> {
            return blockedDomains.toSet()
        }
        
        fun clearBlockedDomains() {
            blockedDomains.clear()
            Log.d(TAG, "Cleared all blocked domains")
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "VPN Service started")
        return START_STICKY
    }

    override fun onRevoke() {
        super.onRevoke()
        Log.d(TAG, "VPN Service revoked")
        stopVpn()
    }

    fun startVpn(): Boolean {
        if (isRunning.get()) {
            Log.d(TAG, "VPN already running")
            return true
        }

        try {
            val builder = Builder()
                .setSession("Content Control VPN")
                .addAddress("10.0.0.2", 32)
                .addDnsServer("8.8.8.8")
                .addDnsServer("8.8.4.4")
                .addRoute("0.0.0.0", 0)

            vpnInterface = builder.establish()
            
            if (vpnInterface != null) {
                isRunning.set(true)
                Log.d(TAG, "VPN interface established")
                startPacketFiltering()
                return true
            } else {
                Log.e(TAG, "Failed to establish VPN interface")
                return false
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error starting VPN: ${e.message}")
            return false
        }
    }

    fun stopVpn() {
        if (isRunning.get()) {
            isRunning.set(false)
            vpnInterface?.close()
            vpnInterface = null
            Log.d(TAG, "VPN stopped")
        }
    }

    private fun startPacketFiltering() {
        Thread {
            try {
                val vpnInput = FileInputStream(vpnInterface?.fileDescriptor)
                val vpnOutput = FileOutputStream(vpnInterface?.fileDescriptor)
                
                val buffer = ByteArray(32767)
                
                while (isRunning.get()) {
                    val length = vpnInput.read(buffer)
                    if (length > 0) {
                        val packet = ByteBuffer.wrap(buffer, 0, length)
                        
                        // Parse IP packet
                        if (packet.get(0).toInt() and 0xF0 shr 4 == 4) { // IPv4
                            val protocol = packet.get(9).toInt() and 0xFF
                            
                            if (protocol == 17) { // UDP
                                handleUdpPacket(packet, vpnOutput)
                            } else if (protocol == 6) { // TCP
                                handleTcpPacket(packet, vpnOutput)
                            } else {
                                // Forward other packets
                                vpnOutput.write(buffer, 0, length)
                            }
                        } else {
                            // Forward non-IPv4 packets
                            vpnOutput.write(buffer, 0, length)
                        }
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error in packet filtering: ${e.message}")
            }
        }.start()
    }

    private fun handleUdpPacket(packet: ByteBuffer, output: FileOutputStream) {
        try {
            // Check if this is a DNS query
            val destPort = packet.getShort(36).toInt() and 0xFFFF
            
            if (destPort == 53) { // DNS port
                val dnsQuery = parseDnsQuery(packet)
                if (dnsQuery != null && isDomainBlocked(dnsQuery)) {
                    Log.d(TAG, "Blocking DNS query for: $dnsQuery")
                    // Send DNS response with blocked IP
                    val blockedResponse = createBlockedDnsResponse(packet, dnsQuery)
                    output.write(blockedResponse)
                    return
                }
            }
            
            // Forward non-blocked packets
            val packetArray = ByteArray(packet.remaining())
            packet.get(packetArray)
            output.write(packetArray)
        } catch (e: Exception) {
            Log.e(TAG, "Error handling UDP packet: ${e.message}")
        }
    }

    private fun handleTcpPacket(packet: ByteBuffer, output: FileOutputStream) {
        try {
            // For TCP, we need to check the destination IP
            val destIp = getDestinationIp(packet)
            if (destIp != null && isIpBlocked(destIp)) {
                Log.d(TAG, "Blocking TCP connection to: $destIp")
                // Drop the packet (don't forward)
                return
            }
            
            // Forward non-blocked packets
            val packetArray = ByteArray(packet.remaining())
            packet.get(packetArray)
            output.write(packetArray)
        } catch (e: Exception) {
            Log.e(TAG, "Error handling TCP packet: ${e.message}")
        }
    }

    private fun parseDnsQuery(packet: ByteBuffer): String? {
        try {
            // Skip IP header (20 bytes) and UDP header (8 bytes)
            val dnsStart = 28
            packet.position(dnsStart)
            
            // Skip DNS header (12 bytes)
            packet.position(dnsStart + 12)
            
            // Parse domain name
            val domain = StringBuilder()
            var length = packet.get().toInt() and 0xFF
            
            while (length != 0) {
                if (domain.isNotEmpty()) {
                    domain.append(".")
                }
                
                for (i in 0 until length) {
                    domain.append(packet.get().toChar())
                }
                
                length = packet.get().toInt() and 0xFF
            }
            
            return domain.toString()
        } catch (e: Exception) {
            Log.e(TAG, "Error parsing DNS query: ${e.message}")
            return null
        }
    }

    private fun getDestinationIp(packet: ByteBuffer): String? {
        try {
            val ip1 = packet.get(16).toInt() and 0xFF
            val ip2 = packet.get(17).toInt() and 0xFF
            val ip3 = packet.get(18).toInt() and 0xFF
            val ip4 = packet.get(19).toInt() and 0xFF
            return "$ip1.$ip2.$ip3.$ip4"
        } catch (e: Exception) {
            Log.e(TAG, "Error getting destination IP: ${e.message}")
            return null
        }
    }

    private fun isIpBlocked(ip: String): Boolean {
        // This is a simplified check - in a real implementation,
        // you would resolve domains to IPs and check against blocked domains
        return false
    }

    private fun createBlockedDnsResponse(originalPacket: ByteBuffer, domain: String): ByteArray {
        // Create a DNS response that points to a blocked IP (like 0.0.0.0)
        // This is a simplified implementation
        val response = ByteArray(originalPacket.remaining())
        originalPacket.get(response)
        
        // Modify the response to return 0.0.0.0 for blocked domains
        // This is a basic implementation - a full DNS response would be more complex
        
        return response
    }

    override fun onDestroy() {
        super.onDestroy()
        stopVpn()
        Log.d(TAG, "VPN Service destroyed")
    }
}
