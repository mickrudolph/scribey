import AppKit
import ApplicationServices

/// Decides whether a dictation needs a leading space by reading the character
/// just before the cursor in the focused text field via the Accessibility API.
enum LeadingSpace {
    enum Decision {
        case needed
        case notNeeded
        /// The focused app doesn't expose its text/cursor through Accessibility.
        case unknown
    }

    /// Characters that already separate words, so no space should follow them.
    private static let noSpaceAfter: Set<Character> = ["(", "[", "{", "\"", "'", "\u{201C}", "\u{2018}", "/", "\t"]

    static func decide() -> Decision {
        let systemWide = AXUIElementCreateSystemWide()
        // A hung target app would otherwise block the main thread for seconds.
        AXUIElementSetMessagingTimeout(systemWide, 0.25)

        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else { return .unknown }
        let focused = focusedRef as! AXUIElement
        AXUIElementSetMessagingTimeout(focused, 0.25)

        var rangeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &rangeRef) == .success,
              let rangeRef, CFGetTypeID(rangeRef) == AXValueGetTypeID() else { return .unknown }
        var selection = CFRange()
        guard AXValueGetValue(rangeRef as! AXValue, .cfRange, &selection) else { return .unknown }

        // Cursor at the very start of the field.
        if selection.location <= 0 { return .notNeeded }

        guard let previous = characterBefore(location: selection.location, in: focused) else { return .unknown }
        if previous.isWhitespace || previous.isNewline || noSpaceAfter.contains(previous) {
            return .notNeeded
        }
        return .needed
    }

    private static func characterBefore(location: CFIndex, in element: AXUIElement) -> Character? {
        // Ask for just the one character; cheaper than reading a whole document.
        var range = CFRange(location: location - 1, length: 1)
        if let rangeValue = AXValueCreate(.cfRange, &range) {
            var stringRef: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                          rangeValue, &stringRef) == .success,
               let s = stringRef as? String, let c = s.last {
                return c
            }
        }
        // Some fields only expose their full value.
        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &valueRef) == .success,
              let value = valueRef as? String else { return nil }
        let utf16 = value as NSString
        guard location - 1 < utf16.length else { return nil }
        let r = utf16.rangeOfComposedCharacterSequence(at: location - 1)
        return utf16.substring(with: r).first
    }
}
