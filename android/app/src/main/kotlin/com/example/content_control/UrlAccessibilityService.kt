package com.example.content_control

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import android.app.usage.UsageStatsManager
import android.content.Context

class UrlAccessibilityService : AccessibilityService() {
    
    companion object {
        private const val TAG = "UrlAccessibilityService"
        private var methodChannel: MethodChannel? = null
        private val pendingEvents = mutableListOf<Map<String, Any>>()
        var serviceInstance: UrlAccessibilityService? = null
        private val restrictedUntilMsByPackage = mutableMapOf<String, Long>()
        private val lastEnforcedAtMsByPackage = mutableMapOf<String, Long>()
        private var globalRestrictedUntilMs: Long = 0L
        private var lastGlobalEnforcedAtMs: Long = 0L
        
        fun setMethodChannel(channel: MethodChannel) {
            methodChannel = channel
            flushPending()
        }

        // Allow other services (e.g., VPN) to emit URLs to Flutter safely
        fun emitUrl(url: String, packageName: String) {
            val event = mapOf(
                "url" to url,
                "packageName" to packageName,
                "timestamp" to System.currentTimeMillis()
            )
            if (methodChannel == null) {
                Log.e(TAG, "MethodChannel null in emitUrl; queueing")
                pendingEvents.add(event)
                return
            }
            Handler(Looper.getMainLooper()).post {
                try {
                    methodChannel?.invokeMethod("onUrlDetected", event)
                } catch (e: Exception) {
                    Log.e(TAG, "emitUrl error: ${e.message}")
                }
            }
        }

        private fun flushPending() {
            if (methodChannel == null) return
            if (pendingEvents.isEmpty()) return
            val handler = Handler(Looper.getMainLooper())
            for (event in pendingEvents) {
                handler.post {
                    try {
                        methodChannel?.invokeMethod("onUrlDetected", event)
                    } catch (e: Exception) {
                        Log.e(TAG, "Error flushing pending event: ${e.message}")
                    }
                }
            }
            pendingEvents.clear()
            Log.d(TAG, "Flushed pending accessibility URL events to Flutter")
        }

        // Restrictions (per-app freeze until specific time)
        fun setAppRestriction(packageName: String, untilMs: Long) {
            restrictedUntilMsByPackage[packageName] = untilMs
            val untilDate = java.util.Date(untilMs)
            Log.d(TAG, "🔒 RESTRICTION SET for $packageName until ${untilDate} (${untilMs}ms)")
        }

        fun clearAppRestriction(packageName: String) {
            restrictedUntilMsByPackage.remove(packageName)
            Log.d(TAG, "Restriction cleared for $packageName")
        }

        fun clearAllRestrictions() {
            restrictedUntilMsByPackage.clear()
            Log.d(TAG, "All restrictions cleared")
        }

        fun checkAppRestrictionImmediately(packageName: String) {
            try {
                // Check if app has reached its limit by calling Flutter
                Handler(Looper.getMainLooper()).post {
                    methodChannel?.invokeMethod("checkAppRestrictionImmediately", mapOf(
                        "packageName" to packageName
                    ))
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error checking app restriction immediately: ${e.message}")
            }
        }

        fun isRestricted(packageName: String): Boolean {
            val until = restrictedUntilMsByPackage[packageName] ?: return false
            val now = System.currentTimeMillis()
            return now < until
        }

        fun isGlobalRestricted(): Boolean {
            val now = System.currentTimeMillis()
            return globalRestrictedUntilMs > 0 && now < globalRestrictedUntilMs
        }

        fun setGlobalRestriction(untilMs: Long) {
            globalRestrictedUntilMs = untilMs
            Log.d(TAG, "Global restriction set until $untilMs")
            // Auto-clear after 2 minutes for smoother UX/testing
            try {
                Handler(Looper.getMainLooper()).postDelayed({
                    try {
                        clearGlobalRestriction()
                        // Also clear stored global limit to avoid immediate re-block
                        serviceInstance?.getSharedPreferences("content_control_prefs", Context.MODE_PRIVATE)
                            ?.edit()
                            ?.putInt("global_daily_limit_minutes", 0)
                            ?.apply()
                        Log.d(TAG, "Global restriction auto-cleared after 2 minutes")
                    } catch (e: Exception) {
                        Log.e(TAG, "Auto clear global restriction error: ${e.message}")
                    }
                }, 120_000L)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to schedule auto-clear: ${e.message}")
            }
        }

        fun clearGlobalRestriction() {
            globalRestrictedUntilMs = 0L
            Log.d(TAG, "Global restriction cleared")
        }

        fun requestLockNow() {
            try {
                serviceInstance?.performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
            } catch (_: Exception) {}
        }
    }
    
    // Debounce and stability tracking to ensure only real, currently visited URLs are emitted
    private var candidateUrl: String? = null
    private var candidatePackage: String? = null
    private var stableCount: Int = 0
    private val lastSentUrlByPackage = mutableMapOf<String, String>()
    private val lastSentAtMsByPackage = mutableMapOf<String, Long>()
    private val minSendIntervalMs = 2000L
    private var lastGlobalCheckedAtMs: Long = 0L
    private val lastInteractionMsByPackage = mutableMapOf<String, Long>()
    
    init {
        Log.d(TAG, "UrlAccessibilityService constructor called")
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        serviceInstance = this
        Log.d(TAG, "AccessibilityService connected and ready!")
        
        val info = AccessibilityServiceInfo().apply {
            eventTypes = AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED or
                        AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED or
                        AccessibilityEvent.TYPE_VIEW_FOCUSED or
                        AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED or
                        AccessibilityEvent.TYPE_VIEW_SCROLLED or
                        AccessibilityEvent.TYPE_VIEW_CLICKED
            feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
            flags = AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS or
                   AccessibilityServiceInfo.FLAG_REPORT_VIEW_IDS or
                   AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
            notificationTimeout = 50
        }
        
        serviceInfo = info
        Log.d(TAG, "AccessibilityService configured with event types: ${info.eventTypes}")
        
        // Start periodic URL checking
        startPeriodicUrlCheck()
    }
    
    private fun startPeriodicUrlCheck() {
        // Start a background thread to periodically check for URL changes
        Thread {
            while (true) {
                try {
                    Thread.sleep(1000) // Check every 1 second; stability filter avoids false positives
                    checkCurrentUrl()
                } catch (e: InterruptedException) {
                    break
                } catch (e: Exception) {
                    Log.e(TAG, "Error in periodic URL check: ${e.message}")
                }
            }
        }.start()
    }
    
    private fun checkCurrentUrl() {
        try {
            val rootNode = rootInActiveWindow
            if (rootNode != null) {
                val packageName = rootNode.packageName?.toString()
                Log.d(TAG, "Checking current app: $packageName")
                
                if (packageName != null && isBrowserPackage(packageName)) {
                    Log.d(TAG, "Browser detected: $packageName, searching for URL...")
                } else {
                    Log.d(TAG, "Package not recognized as browser: $packageName — attempting heuristic extraction")
                }
                
                if (packageName != null && isBrowserPackage(packageName)) {
                    val url = extractUrlFromNode(rootNode)
                    if (url != null && isValidUrl(url)) {
                        val lastInt = lastInteractionMsByPackage[packageName] ?: 0L
                        if (System.currentTimeMillis() - lastInt <= 3000) {
                            Log.d(TAG, "Periodic check found URL candidate: $url in $packageName (recent interaction)")
                            considerUrlCandidate(url, packageName)
                        } else {
                            Log.d(TAG, "Skipping periodic candidate due to no recent interaction")
                        }
                    } else {
                        Log.d(TAG, "No valid URL found in window for $packageName")
                    }
                }
            } else {
                Log.d(TAG, "Root node is null")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error in checkCurrentUrl: ${e.message}")
        }
    }

    private fun considerUrlCandidate(url: String, packageName: String) {
        try {
            if (!isValidUrl(url)) return
            if (!isBrowserPackage(packageName)) return
            val lastInt = lastInteractionMsByPackage[packageName] ?: 0L
            if (System.currentTimeMillis() - lastInt > 3000) {
                Log.d(TAG, "Skipping URL candidate (no recent user interaction): $url (pkg=$packageName)")
                return
            }
            if (candidateUrl == url && candidatePackage == packageName) {
                stableCount++
            } else {
                candidateUrl = url
                candidatePackage = packageName
                stableCount = 1
            }

            if (stableCount >= 2) { // require stability across at least two observations
                val now = System.currentTimeMillis()
                val lastUrl = lastSentUrlByPackage[packageName]
                val lastAt = lastSentAtMsByPackage[packageName] ?: 0L
                if (lastUrl != url || (now - lastAt) >= minSendIntervalMs) {
                    Log.d(TAG, "Sending stable URL: $url (pkg=$packageName)")
                    sendUrlToFlutter(url, packageName)
                    lastSentUrlByPackage[packageName] = url
                    lastSentAtMsByPackage[packageName] = now
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "considerUrlCandidate error: ${e.message}")
        }
    }

    private fun sendBrowserPulse(packageName: String) {
        try {
            if (methodChannel == null) return
            Handler(Looper.getMainLooper()).post {
                try {
                    methodChannel?.invokeMethod(
                        "onBrowserPulse",
                        mapOf(
                            "packageName" to packageName,
                            "timestamp" to System.currentTimeMillis()
                        )
                    )
                } catch (e: Exception) {
                    Log.e(TAG, "Error sending browser pulse: ${e.message}")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "sendBrowserPulse error: ${e.message}")
        }
    }
    
    private fun isBrowserPackage(packageName: String): Boolean {
        val browserPackages = listOf(
            "com.android.chrome",
            "org.mozilla.firefox",
            "com.microsoft.emmx",
            "com.opera.browser",
            "com.sec.android.app.sbrowser",
            "com.UCMobile.intl",
            "com.brave.browser",
            "com.android.browser",
            "com.opera.mini.native",
            "com.duckduckgo.mobile.android",
            "com.vivaldi.browser",
            "com.google.android.apps.chrome",
            "com.chrome.beta",
            "com.chrome.dev",
            "com.chrome.canary",
            "org.mozilla.firefox_beta",
            "org.mozilla.fennec_fdroid",
            "com.mi.globalbrowser",
            "com.huawei.browser",
            "com.samsung.android.app.sbrowser",
            "com.samsung.android.sbrowser",
            "com.oneplus.browser",
            "com.coloros.browser",
            "com.oppo.browser"
        )
        Log.d(TAG, "Checking if $packageName is browser: ${browserPackages.contains(packageName)}")
        return browserPackages.contains(packageName)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        event?.let { accessibilityEvent ->
            Log.d(TAG, "Accessibility event: ${accessibilityEvent.eventType}, package: ${accessibilityEvent.packageName}")
            
            when (accessibilityEvent.eventType) {
                AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED,
                AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED,
                AccessibilityEvent.TYPE_VIEW_FOCUSED,
                AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,
                AccessibilityEvent.TYPE_VIEW_SCROLLED,
                AccessibilityEvent.TYPE_VIEW_CLICKED -> {
                    Log.d(TAG, "Processing event for package: ${accessibilityEvent.packageName}")
                    // DISABLED: Global restriction check
                    // checkAndUpdateGlobalRestriction()
                    // if (isGlobalRestricted()) {
                    //     val now = System.currentTimeMillis()
                    //     if (now - lastGlobalEnforcedAtMs > 1500) {
                    //         Log.d(TAG, "Global restriction active — enforcing")
                    //         try {
                    //             performGlobalAction(GLOBAL_ACTION_HOME)
                    //         } catch (_: Exception) {}
                    //         lastGlobalEnforcedAtMs = now
                    //     }
                    //     return
                    // }
                    val pkg = accessibilityEvent.packageName?.toString()
                    if (!pkg.isNullOrEmpty() && (accessibilityEvent.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED || accessibilityEvent.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED)) {
                        lastInteractionMsByPackage[pkg] = System.currentTimeMillis()
                        
                        // Check if this app should be restricted immediately on any interaction
                        checkAppRestrictionImmediately(pkg)
                    }
                    if (!pkg.isNullOrEmpty() && isRestricted(pkg)) {
                        val now = System.currentTimeMillis()
                        val last = lastEnforcedAtMsByPackage[pkg] ?: 0L
                        if (now - last > 500) { // Reduced to 500ms for even faster response
                            Log.d(TAG, "🔒 RESTRICTION ACTIVE for $pkg — enforcing block (${(now - last)}ms since last)")
                            try {
                                // Send multiple home actions for better enforcement
                                for (i in 1..3) {
                                    performGlobalAction(GLOBAL_ACTION_HOME)
                                    Thread.sleep(100) // Small delay between actions
                                }
                                Log.d(TAG, "✅ Successfully sent multiple HOME actions for restricted app: $pkg")
                            } catch (e: Exception) {
                                Log.e(TAG, "❌ Failed to send HOME action for $pkg: ${e.message}")
                            }
                            lastEnforcedAtMsByPackage[pkg] = now
                        }
                        return
                    }
                    extractUrlFromEvent(accessibilityEvent)
                }
            }
        }
    }

    private fun checkAndUpdateGlobalRestriction() {
        try {
            val now = System.currentTimeMillis()
            if (now - lastGlobalCheckedAtMs < 10_000) return
            lastGlobalCheckedAtMs = now
            val prefs = getSharedPreferences("content_control_prefs", Context.MODE_PRIVATE)
            val limitMinutes = prefs.getInt("global_daily_limit_minutes", 0)
            if (limitMinutes <= 0) return

            val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val startOfDay = java.util.Calendar.getInstance().apply {
                set(java.util.Calendar.HOUR_OF_DAY, 0)
                set(java.util.Calendar.MINUTE, 0)
                set(java.util.Calendar.SECOND, 0)
                set(java.util.Calendar.MILLISECOND, 0)
            }.timeInMillis
            val end = System.currentTimeMillis()
            val usageStats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, startOfDay, end)
            var totalMs = 0L
            for (stat in usageStats) {
                totalMs += stat.totalTimeInForeground
            }
            val usedMinutes = (totalMs / 60000L).toInt()
            if (usedMinutes >= limitMinutes && !isGlobalRestricted()) {
                val cal = java.util.Calendar.getInstance().apply {
                    set(java.util.Calendar.HOUR_OF_DAY, 24)
                    set(java.util.Calendar.MINUTE, 0)
                    set(java.util.Calendar.SECOND, 0)
                    set(java.util.Calendar.MILLISECOND, 0)
                }
                setGlobalRestriction(cal.timeInMillis)
                Log.d(TAG, "Global limit reached ($usedMinutes/$limitMinutes). Restricting until EOD.")
            }
        } catch (e: Exception) {
            Log.e(TAG, "checkAndUpdateGlobalRestriction error: ${e.message}")
        }
    }

    private fun extractUrlFromEvent(event: AccessibilityEvent) {
        val packageName = event.packageName?.toString()
        Log.d(TAG, "Extracting URL from event for package: $packageName, event type: ${event.eventType}")
        
        if (packageName != null && isBrowserPackage(packageName)) {
            Log.d(TAG, "Browser detected: $packageName, extracting URL...")
            
            // Prefer the source node if it's an address bar; avoid using generic event text
            val src = event.source
            if (src != null) {
                try {
                    if (isAddressBarNode(src)) {
                        val t = src.text?.toString() ?: ""
                        val c = src.contentDescription?.toString() ?: ""
                        val h = src.hintText?.toString() ?: ""
                        val candidates = listOf(t, c, h).map { it.trim() }.filter { it.isNotEmpty() }
                        for (candidate in candidates) {
                            val extracted = extractUrlFromText(candidate) ?: candidate
                            if (isValidUrl(extracted)) {
                                Log.d(TAG, "Found URL candidate in address bar source: $extracted")
                                considerUrlCandidate(extracted, packageName)
                                return
                            }
                        }
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error reading source node: ${e.message}")
                }
            }
            
            // Strict-only: scan tree but read ONLY from address bar node
            val rootNode = rootInActiveWindow
            if (rootNode != null) {
                val url = extractUrlFromNode(rootNode)
                if (url != null && isValidUrl(url)) {
                    Log.d(TAG, "Valid URL candidate (address bar only): $url in $packageName")
                    considerUrlCandidate(url, packageName)
                } else {
                    sendBrowserPulse(packageName)
                }
            }
        } else {
            Log.d(TAG, "Not a browser app: $packageName")
        }
    }

    private fun extractUrlFromNode(node: AccessibilityNodeInfo?): String? {
        if (node == null) return null

        // Strict: Only read from the address bar node to avoid top-sites/history tiles
        val addressBar = findFirstAddressBarNode(node)
        if (addressBar != null) {
            val text = addressBar.text?.toString() ?: ""
            val contentDesc = addressBar.contentDescription?.toString() ?: ""
            val hintText = addressBar.hintText?.toString() ?: ""

            val candidates = listOf(text, contentDesc, hintText).map { it.trim() }.filter { it.isNotEmpty() }
            for (candidate in candidates) {
                if (isValidUrl(candidate)) {
                    Log.d(TAG, "Address bar URL: $candidate")
                    return candidate
                }
                val extracted = extractUrlFromText(candidate)
                if (extracted != null && isValidUrl(extracted)) {
                    Log.d(TAG, "Address bar extracted URL: $extracted")
                    return extracted
                }
            }
        }

        // Heuristic: scan visible text nodes for http/https/www patterns
        val textBuf = StringBuilder()
        fun collectText(n: AccessibilityNodeInfo?) {
            if (n == null) return
            val t = n.text?.toString()
            if (!t.isNullOrBlank()) textBuf.append(' ').append(t)
            for (i in 0 until n.childCount) collectText(n.getChild(i))
        }
        collectText(node)
        val heuristic = extractUrlFromText(textBuf.toString())
        if (heuristic != null && isValidUrl(heuristic)) {
            Log.d(TAG, "Heuristic extracted URL: $heuristic")
            return heuristic
        }

        return null
    }

    private fun isProbablyUrl(text: String): Boolean {
        val t = text.trim()
        if (t.isEmpty()) return false
        if (t.contains(' ')) return false
        val invalidSchemes = listOf(
            "chrome://", "about:", "file://", "data:", "javascript:", "mailto:",
            "tel:", "sms:", "content://", "android-app://", "intent://", "market://", "play://"
        )
        for (s in invalidSchemes) {
            if (t.startsWith(s, ignoreCase = true) || t.contains(s, ignoreCase = true)) return false
        }
        val httpPattern = Regex("^https?://[^\\s]+$", RegexOption.IGNORE_CASE)
        val wwwPattern = Regex("^www\\.[^\\s]+$", RegexOption.IGNORE_CASE)
        val schemelessPattern = Regex("^[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}(/[^\\s]*)?$", RegexOption.IGNORE_CASE)
        return httpPattern.matches(t) || wwwPattern.matches(t) || schemelessPattern.matches(t)
    }

    private fun findFirstAddressBarNode(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        if (node == null) return null
        if (isAddressBarNode(node)) return node
        for (i in 0 until node.childCount) {
            val child = node.getChild(i)
            val res = findFirstAddressBarNode(child)
            if (res != null) return res
        }
        return null
    }

    private fun isAddressBarNode(node: AccessibilityNodeInfo): Boolean {
        val className = node.className?.toString() ?: ""
        val text = node.text?.toString() ?: ""
        val contentDesc = node.contentDescription?.toString() ?: ""
        val viewId = node.viewIdResourceName?.toString() ?: ""
        val looksLikeUrl = isProbablyUrl(text)
        
        // Only consider nodes that are clearly address bars in browsers
        val isAddressBar = (
            // Chrome patterns - very specific
            (className.contains("EditText", ignoreCase = true) && 
             (viewId.contains("url_bar", ignoreCase = true) || 
              viewId.contains("address_bar", ignoreCase = true) ||
              viewId.contains("location_bar", ignoreCase = true) ||
              viewId.contains("omnibox", ignoreCase = true)) &&
             text.isNotEmpty() &&
             looksLikeUrl) ||
            
            // Firefox patterns
            (className.contains("AutoCompleteEditText", ignoreCase = true) && 
             viewId.contains("url_bar", ignoreCase = true) &&
             text.isNotEmpty() &&
             looksLikeUrl) ||
            
            // Edge patterns
            (className.contains("UrlBar", ignoreCase = true) &&
             text.isNotEmpty() &&
             looksLikeUrl) ||
            
            // Samsung Browser patterns
            (viewId.contains("url_input", ignoreCase = true) && 
             className.contains("EditText", ignoreCase = true) &&
             text.isNotEmpty() &&
             looksLikeUrl)
        )
        
        // Additional check: if it's an editable field that contains a real URL
        val isEditableWithRealUrl = node.isEditable && text.isNotEmpty() && 
            looksLikeUrl &&
            !text.contains("chrome://") &&
            !text.contains("about:") &&
            !text.contains("file://") &&
            !text.contains("data:")
        
        val result = isAddressBar || isEditableWithRealUrl
        
        if (result) {
            Log.d(TAG, "Address bar detected - Class: $className, ViewId: $viewId, Text: $text")
        }
        
        return result
    }

    private fun extractUrlFromText(text: String): String? {
        // Only look for real web URLs, not dummy text
        val patterns = listOf(
            // Full URLs with protocol - most reliable
            Regex("https?://[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}[\\w\\-._~:/?#\\[\\]@!\\$&'()*+,;=%]*", RegexOption.IGNORE_CASE),
            // URLs starting with www - also reliable
            Regex("www\\.[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}[\\w\\-._~:/?#\\[\\]@!\\$&'()*+,;=%]*", RegexOption.IGNORE_CASE)
        )
        
        for (pattern in patterns) {
            val match = pattern.find(text)
            if (match != null) {
                val url = match.value.trim()
                if (url.isNotEmpty() && isValidUrl(url)) {
                    Log.d(TAG, "Extracted URL using pattern: $url")
                    return url
                }
            }
        }
        
        return null
    }

    private fun isValidUrl(text: String): Boolean {
        if (text.length < 8) return false // Minimum length for real URLs
        
        // Clean the text first
        val cleanText = text.trim()
        if (cleanText.contains(" ")) return false
        
        // Reject placeholder texts and internal browser URLs (do not block real domains)
        val invalidPatterns = listOf(
            "Browser Activity Detected",
            "Browser Activity",
            "Activity Detected",
            "chrome://newtab",
            "chrome://new-tab-page",
            "chrome://",
            "about:blank",
            "about:newtab",
            "about:",
            "localhost",
            "127.0.0.1",
            "file://",
            "chrome-extension://",
            "moz-extension://",
            "edge://",
            "opera://",
            "data:",
            "javascript:",
            "mailto:",
            "tel:",
            "sms:",
            "content://",
            "android-app://",
            "intent://",
            "market://",
            "play://",
            "Search",
            "Search Google",
            "Enter search term",
            "Type to search",
            "Address bar",
            "URL bar",
            "Location bar"
        )
        
        val lowerText = cleanText.lowercase()
        for (pattern in invalidPatterns) {
            if (lowerText.contains(pattern.lowercase())) {
                Log.d(TAG, "Rejected invalid URL pattern: $pattern in $cleanText")
                return false
            }
        }
        
        // Only accept real web URLs with proper domain structure
        val validPatterns = listOf(
            "^https?://[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}.*",  // http/https with domain
            "^www\\.[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}.*",     // www with domain
            "^[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}(/[^\\s]*)?$"   // scheme-less domain with optional path
        )
        
        val isValid = validPatterns.any { pattern ->
            cleanText.matches(Regex(pattern, RegexOption.IGNORE_CASE))
        }
        
        // Additional validation: must contain a real domain and not be internal scheme
        if (isValid) {
            val hasRealDomain = cleanText.contains(".") && 
                               !cleanText.contains("chrome://") &&
                               !cleanText.contains("about:") &&
                               !cleanText.contains("file://") &&
                               !cleanText.contains("data:")
            
            if (hasRealDomain) {
                Log.d(TAG, "Valid URL detected: $cleanText")
                return true
            } else {
                Log.d(TAG, "Rejected internal/placeholder URL: $cleanText")
            }
        }
        
        Log.d(TAG, "Invalid URL rejected: $cleanText")
        return false
    }

    private fun sendUrlToFlutter(url: String, packageName: String) {
        try {
            Log.d(TAG, "Sending URL to Flutter: $url from $packageName")
            if (methodChannel == null) {
                Log.e(TAG, "❌ MethodChannel is null, queueing event for later send")
                pendingEvents.add(
                    mapOf(
                        "url" to url,
                        "packageName" to packageName,
                        "timestamp" to System.currentTimeMillis()
                    )
                )
                return
            }
            Handler(Looper.getMainLooper()).post {
                methodChannel?.invokeMethod("onUrlDetected", mapOf(
                    "url" to url,
                    "packageName" to packageName,
                    "timestamp" to System.currentTimeMillis()
                ))
            }
            Log.d(TAG, "URL sent successfully to Flutter")
        } catch (e: Exception) {
            Log.e(TAG, "Error sending URL to Flutter: ${e.message}")
        }
    }

    override fun onInterrupt() {
        Log.d(TAG, "AccessibilityService interrupted")
    }

    override fun onDestroy() {
        super.onDestroy()
        Log.d(TAG, "AccessibilityService destroyed")
        serviceInstance = null
    }
}