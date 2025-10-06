package com.example.content_control

import android.content.Intent
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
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
        // Ensure VPN interface is actually established
        if (!isRunning.get()) {
            val ok = startVpn()
            Log.d(TAG, "startVpn invoked from onStartCommand -> $ok")
        }
        return START_STICKY
    }

    override fun onRevoke() {
        super.onRevoke()
        Log.d(TAG, "VPN Service revoked")
        // Attempt to keep service running unless explicitly stopped by user
        stopVpn()
        val prefs = getSharedPreferences("content_control_prefs", Context.MODE_PRIVATE)
        val shouldRestart = prefs.getBoolean("tracking_enabled", false)
        if (shouldRestart) {
            Log.d(TAG, "Revoke received but tracking enabled; restarting service")
            val intent = Intent(this, UrlBlockingVpnService::class.java)
            startForegroundService(intent)
        }
    }

    fun startVpn(): Boolean {
        if (isRunning.get()) {
            Log.d(TAG, "VPN already running")
            return true
        }

        try {
            startAsForeground()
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

    private fun startAsForeground() {
        val channelId = "content_control_monitor"
        val channelName = "Content Control Monitoring"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (nm.getNotificationChannel(channelId) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(channelId, channelName, NotificationManager.IMPORTANCE_LOW)
                )
            }
        }
        val intent = Intent(this, MainActivity::class.java)
        val pi = PendingIntent.getActivity(
            this, 0, intent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        )
        val notification = NotificationCompat.Builder(this, channelId)
            .setContentTitle("Content Control active")
            .setContentText("Monitoring network to detect visited domains")
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentIntent(pi)
            .setOngoing(true)
            .build()
        startForeground(1, notification)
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
                // Also emit domain queries as URL candidates for higher accuracy
                // Do not emit DNS domain candidates as visited URLs; only use for blocking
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
          // Basic header parsing
          val ipHeaderLen = (packet.get(0).toInt() and 0x0F) * 4
          val tcpStart = ipHeaderLen
          if (packet.limit() < tcpStart + 20) {
              // Invalid TCP header; forward as-is
              val packetArray = ByteArray(packet.remaining())
              packet.get(packetArray)
              output.write(packetArray)
              return
          }

          val destPort = ((packet.get(tcpStart + 2).toInt() and 0xFF) shl 8) or (packet.get(tcpStart + 3).toInt() and 0xFF)
          val dataOffset = ((packet.get(tcpStart + 12).toInt() ushr 4) and 0x0F) * 4
          val payloadOffset = tcpStart + dataOffset
          val payloadLen = packet.limit() - payloadOffset

          // Block by IP if configured
          val destIp = getDestinationIp(packet)
          if (destIp != null && isIpBlocked(destIp)) {
              Log.d(TAG, "Blocking TCP connection to: $destIp:$destPort")
              return
          }

          // Try to extract domain from TLS SNI or HTTP Host header
          if (payloadLen > 0) {
              try {
                  val domain = when (destPort) {
                      443 -> extractSni(packet, payloadOffset, payloadLen)
                      80 -> extractHttpHost(packet, payloadOffset, payloadLen)
                      else -> null
                  }
                  // Do not emit VPN domain candidates to URL list; only use for blocking
              } catch (e: Exception) {
                  Log.e(TAG, "Error extracting domain from TCP: ${e.message}")
              }
          }

          // Forward packet unchanged (simple passthrough)
          val packetArray = ByteArray(packet.remaining())
          packet.get(packetArray)
          output.write(packetArray)
        } catch (e: Exception) {
            Log.e(TAG, "Error handling TCP packet: ${e.message}")
        }
    }

  private fun extractHttpHost(packet: ByteBuffer, offset: Int, length: Int): String? {
      return try {
          val arr = ByteArray(length)
          val oldPos = packet.position()
          packet.position(offset)
          packet.get(arr, 0, length)
          packet.position(oldPos)
          val text = String(arr, Charsets.ISO_8859_1)
          val idx = text.indexOf("\r\nHost:", ignoreCase = true).let { if (it >= 0) it else text.indexOf("Host:", ignoreCase = true) }
          if (idx >= 0) {
              val start = text.indexOf(':', idx) + 1
              if (start > 0) {
                  val end = text.indexOf('\r', start).let { if (it >= 0) it else text.indexOf('\n', start) }
                  val host = if (end > start) text.substring(start, end).trim() else text.substring(start).trim()
                  if (host.isNotEmpty()) host else null
              } else null
          } else null
      } catch (_: Exception) { null }
  }

  private fun extractSni(packet: ByteBuffer, offset: Int, length: Int): String? {
      // Minimal TLS ClientHello SNI parser
      try {
          val oldPos = packet.position()
          packet.position(offset)
          if (length < 5) { packet.position(oldPos); return null }
          val contentType = packet.get().toInt() and 0xFF
          if (contentType != 22) { packet.position(oldPos); return null } // handshake
          // Skip version (2) and record length (2)
          packet.get(); packet.get(); packet.get(); packet.get()
          if (packet.remaining() < 4) { packet.position(oldPos); return null }
          val handshakeType = packet.get().toInt() and 0xFF
          if (handshakeType != 1) { packet.position(oldPos); return null } // client hello
          // Skip handshake length (3), version (2)
          packet.get(); packet.get(); packet.get(); packet.get(); packet.get()
          // Skip random (32)
          packet.position(packet.position() + 32)
          // Session ID
          if (packet.remaining() < 1) { packet.position(oldPos); return null }
          val sessionIdLen = packet.get().toInt() and 0xFF
          if (packet.remaining() < sessionIdLen) { packet.position(oldPos); return null }
          packet.position(packet.position() + sessionIdLen)
          // Cipher suites
          if (packet.remaining() < 2) { packet.position(oldPos); return null }
          val cipherLen = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
          if (packet.remaining() < cipherLen) { packet.position(oldPos); return null }
          packet.position(packet.position() + cipherLen)
          // Compression methods
          if (packet.remaining() < 1) { packet.position(oldPos); return null }
          val compLen = packet.get().toInt() and 0xFF
          if (packet.remaining() < compLen) { packet.position(oldPos); return null }
          packet.position(packet.position() + compLen)
          // Extensions
          if (packet.remaining() < 2) { packet.position(oldPos); return null }
          val extLen = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
          var read = 0
          while (read + 4 <= extLen && packet.remaining() >= 4) {
              val extType = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
              val extSize = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
              read += 4
              if (packet.remaining() < extSize) break
              if (extType == 0) {
                  // SNI
                  if (extSize < 5) break
                  val sniListLen = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
                  if (packet.remaining() < sniListLen) break
                  val nameType = packet.get().toInt() and 0xFF
                  val nameLen = ((packet.get().toInt() and 0xFF) shl 8) or (packet.get().toInt() and 0xFF)
                  if (nameType == 0 && nameLen > 0 && packet.remaining() >= nameLen) {
                      val nameBytes = ByteArray(nameLen)
                      packet.get(nameBytes)
                      val host = String(nameBytes)
                      packet.position(oldPos)
                      return host
                  } else {
                      // Skip remaining
                      packet.position(packet.position() + (sniListLen - 3))
                  }
              } else {
                  // Skip this extension
                  packet.position(packet.position() + extSize)
              }
              read += extSize
          }
          packet.position(oldPos)
          return null
      } catch (e: Exception) {
          return null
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
