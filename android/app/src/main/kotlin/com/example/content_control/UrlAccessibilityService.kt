package com.example.content_control

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import io.flutter.plugin.common.MethodChannel

class UrlAccessibilityService : AccessibilityService() {
    
    companion object {
        private const val TAG = "UrlAccessibilityService"
        private var methodChannel: MethodChannel? = null
        
        fun setMethodChannel(channel: MethodChannel) {
            methodChannel = channel
        }
    }
    
    init {
        Log.d(TAG, "UrlAccessibilityService constructor called")
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.d(TAG, "AccessibilityService connected and ready!")
        
        val info = AccessibilityServiceInfo().apply {
            eventTypes = AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED or
                        AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED or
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
                    Thread.sleep(3000) // Check every 3 seconds to reduce false positives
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
                    val url = extractUrlFromNode(rootNode)
                    if (url != null && isValidUrl(url)) {
                        Log.d(TAG, "Periodic check found URL: $url in $packageName")
                        sendUrlToFlutter(url, packageName)
                    } else {
                        Log.d(TAG, "No valid URL found in $packageName")
                    }
                } else {
                    Log.d(TAG, "Not a browser app: $packageName")
                }
            } else {
                Log.d(TAG, "Root node is null")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error in checkCurrentUrl: ${e.message}")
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
                AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED,
                AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED,
                AccessibilityEvent.TYPE_VIEW_FOCUSED,
                AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,
                AccessibilityEvent.TYPE_VIEW_SCROLLED,
                AccessibilityEvent.TYPE_VIEW_CLICKED -> {
                    Log.d(TAG, "Processing event for package: ${accessibilityEvent.packageName}")
                    extractUrlFromEvent(accessibilityEvent)
                }
            }
        }
    }

    private fun extractUrlFromEvent(event: AccessibilityEvent) {
        val packageName = event.packageName?.toString()
        Log.d(TAG, "Extracting URL from event for package: $packageName, event type: ${event.eventType}")
        
        if (packageName != null && isBrowserPackage(packageName)) {
            Log.d(TAG, "Browser detected: $packageName, extracting URL...")
            
            // First try to get URL from event text
            val eventText = event.text?.joinToString(" ") ?: ""
            Log.d(TAG, "Event text: $eventText")
            
            if (eventText.isNotEmpty()) {
                val urlFromEvent = extractUrlFromText(eventText)
                if (urlFromEvent != null && isValidUrl(urlFromEvent)) {
                    Log.d(TAG, "Found URL in event text: $urlFromEvent")
                    sendUrlToFlutter(urlFromEvent, packageName)
                    return
                }
            }
            
            // Try to get URL from content description
            val contentDescription = event.contentDescription?.toString() ?: ""
            Log.d(TAG, "Event content description: $contentDescription")
            
            if (contentDescription.isNotEmpty()) {
                val urlFromDesc = extractUrlFromText(contentDescription)
                if (urlFromDesc != null && isValidUrl(urlFromDesc)) {
                    Log.d(TAG, "Found URL in content description: $urlFromDesc")
                    sendUrlToFlutter(urlFromDesc, packageName)
                    return
                }
            }
            
            // Get the root node and search for URL
            val rootNode = rootInActiveWindow
            if (rootNode != null) {
                Log.d(TAG, "Searching for URL in accessibility tree...")
                val url = extractUrlFromNode(rootNode)
                
                if (url != null && isValidUrl(url)) {
                    Log.d(TAG, "Valid URL found in accessibility tree: $url in $packageName")
                    sendUrlToFlutter(url, packageName)
                } else {
                    Log.d(TAG, "No valid URL found in accessibility tree for $packageName")
                }
            } else {
                Log.d(TAG, "Root node is null for $packageName")
            }
        } else {
            Log.d(TAG, "Not a browser app: $packageName")
        }
    }

    private fun extractUrlFromNode(node: AccessibilityNodeInfo?): String? {
        if (node == null) return null
        
        // Check common URL bar patterns in browsers
        val url = findUrlInNode(node)
        if (url != null) {
            Log.d(TAG, "Found URL in node: $url")
            return url
        }
        
        // Recursively search child nodes
        for (i in 0 until node.childCount) {
            val childUrl = extractUrlFromNode(node.getChild(i))
            if (childUrl != null) {
                Log.d(TAG, "Found URL in child node: $childUrl")
                return childUrl
            }
        }
        
        return null
    }

    private fun findUrlInNode(node: AccessibilityNodeInfo): String? {
        val text = node.text?.toString() ?: ""
        val contentDesc = node.contentDescription?.toString() ?: ""
        val hintText = node.hintText?.toString() ?: ""
        val className = node.className?.toString() ?: ""
        val viewId = node.viewIdResourceName?.toString() ?: ""
        
        Log.d(TAG, "Checking node - Text: '$text', ContentDesc: '$contentDesc', Hint: '$hintText', Class: '$className', ViewId: '$viewId'")
        
        // Check for URL in text
        if (text.isNotEmpty()) {
            if (isValidUrl(text)) {
                Log.d(TAG, "Found valid URL in text: $text")
                return text
            }
            val urlFromText = extractUrlFromText(text)
            if (urlFromText != null) {
                Log.d(TAG, "Extracted URL from text: $urlFromText")
                return urlFromText
            }
        }
        
        // Check for content description (common in address bars)
        if (contentDesc.isNotEmpty()) {
            if (isValidUrl(contentDesc)) {
                Log.d(TAG, "Found valid URL in content description: $contentDesc")
                return contentDesc
            }
            val urlFromDesc = extractUrlFromText(contentDesc)
            if (urlFromDesc != null) {
                Log.d(TAG, "Extracted URL from content description: $urlFromDesc")
                return urlFromDesc
            }
        }
        
        // Check for hint text
        if (hintText.isNotEmpty()) {
            if (isValidUrl(hintText)) {
                Log.d(TAG, "Found valid URL in hint text: $hintText")
                return hintText
            }
            val urlFromHint = extractUrlFromText(hintText)
            if (urlFromHint != null) {
                Log.d(TAG, "Extracted URL from hint text: $urlFromHint")
                return urlFromHint
            }
        }
        
        // Check if this node looks like an address bar
        if (isAddressBarNode(node)) {
            Log.d(TAG, "Node appears to be address bar")
            // Try to get text from editable fields
            if (node.isEditable && text.isNotEmpty()) {
                Log.d(TAG, "Editable address bar with text: $text")
                return text
            }
        }
        
        // More aggressive URL detection - check for any text that looks like a URL
        val allText = "$text $contentDesc $hintText"
        if (allText.isNotEmpty()) {
            val urlFromAll = extractUrlFromText(allText)
            if (urlFromAll != null) {
                Log.d(TAG, "Found URL in combined text: $urlFromAll")
                return urlFromAll
            }
        }
        
        return null
    }

    private fun isAddressBarNode(node: AccessibilityNodeInfo): Boolean {
        val className = node.className?.toString() ?: ""
        val text = node.text?.toString() ?: ""
        val contentDesc = node.contentDescription?.toString() ?: ""
        val viewId = node.viewIdResourceName?.toString() ?: ""
        
        // Only consider nodes that are clearly address bars in browsers
        val isAddressBar = (
            // Chrome patterns - very specific
            (className.contains("EditText", ignoreCase = true) && 
             (viewId.contains("url_bar", ignoreCase = true) || 
              viewId.contains("address_bar", ignoreCase = true) ||
              viewId.contains("location_bar", ignoreCase = true) ||
              viewId.contains("omnibox", ignoreCase = true)) &&
             text.isNotEmpty() &&
             (text.contains("http://") || text.contains("https://") || text.contains("www."))) ||
            
            // Firefox patterns
            (className.contains("AutoCompleteEditText", ignoreCase = true) && 
             viewId.contains("url_bar", ignoreCase = true) &&
             text.isNotEmpty() &&
             (text.contains("http://") || text.contains("https://") || text.contains("www."))) ||
            
            // Edge patterns
            (className.contains("UrlBar", ignoreCase = true) &&
             text.isNotEmpty() &&
             (text.contains("http://") || text.contains("https://") || text.contains("www."))) ||
            
            // Samsung Browser patterns
            (viewId.contains("url_input", ignoreCase = true) && 
             className.contains("EditText", ignoreCase = true) &&
             text.isNotEmpty() &&
             (text.contains("http://") || text.contains("https://") || text.contains("www.")))
        )
        
        // Additional check: if it's an editable field that contains a real URL
        val isEditableWithRealUrl = node.isEditable && text.isNotEmpty() && 
            (text.contains("http://") || text.contains("https://") || 
             (text.contains("www.") && text.contains("."))) &&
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
        
        // Reject dummy/placeholder URLs and internal browser URLs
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
            "facebook.com",
            "youtube.com",
            "gmail.com",
            "google.com",
            "Search",
            "Search Google",
            "Enter search term",
            "Type to search",
            "Address bar",
            "URL bar",
            "Location bar",
            "step.org.pk",
            "www.step.org.pk",
            "example.com",
            "test.com",
            "demo.com",
            "sample.com",
            "placeholder.com",
            "dummy.com",
            "fake.com",
            "mock.com",
            "temp.com",
            "temporary.com",
            "default.com",
            "browser.com",
            "newtab.com",
            "homepage.com",
            "wikipedia.org",
            "accuweather.com",
            "merriam-webster.com",
            "en.wikipedia.org",
            "www.accuweather.com",
            "www.merriam-webster.com"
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
            "^www\\.[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}.*"      // www with domain
        )
        
        val isValid = validPatterns.any { pattern ->
            cleanText.matches(Regex(pattern, RegexOption.IGNORE_CASE))
        }
        
        // Additional validation: must contain a real domain and not be dummy
        if (isValid) {
            val hasRealDomain = cleanText.contains(".") && 
                               !cleanText.contains("chrome://") &&
                               !cleanText.contains("about:") &&
                               !cleanText.contains("file://") &&
                               !cleanText.contains("data:") &&
                               !cleanText.contains("step.org.pk") &&
                               !cleanText.contains("example.com") &&
                               !cleanText.contains("test.com") &&
                               !cleanText.contains("demo.com") &&
                               !cleanText.contains("sample.com") &&
                               !cleanText.contains("placeholder.com") &&
                               !cleanText.contains("dummy.com") &&
                               !cleanText.contains("fake.com") &&
                               !cleanText.contains("mock.com") &&
                               !cleanText.contains("temp.com") &&
                               !cleanText.contains("temporary.com") &&
                               !cleanText.contains("default.com") &&
                               !cleanText.contains("browser.com") &&
                               !cleanText.contains("newtab.com") &&
                               !cleanText.contains("homepage.com") &&
                               !cleanText.contains("wikipedia.org") &&
                               !cleanText.contains("accuweather.com") &&
                               !cleanText.contains("merriam-webster.com") &&
                               !cleanText.contains("en.wikipedia.org") &&
                               !cleanText.contains("www.accuweather.com") &&
                               !cleanText.contains("www.merriam-webster.com")
            
            if (hasRealDomain) {
                Log.d(TAG, "Valid URL detected: $cleanText")
                return true
            } else {
                Log.d(TAG, "Rejected dummy/placeholder URL: $cleanText")
            }
        }
        
        Log.d(TAG, "Invalid URL rejected: $cleanText")
        return false
    }

    private fun sendUrlToFlutter(url: String, packageName: String) {
        try {
            Log.d(TAG, "Sending URL to Flutter: $url from $packageName")
            methodChannel?.invokeMethod("onUrlDetected", mapOf(
                "url" to url,
                "packageName" to packageName,
                "timestamp" to System.currentTimeMillis()
            ))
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
    }
}