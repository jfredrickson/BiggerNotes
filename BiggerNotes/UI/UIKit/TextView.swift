//
//  TextView.swift
//  BiggerNotes
//
//  Created by Jeff Fredrickson on 2/2/23.
//

import SwiftUI

struct TextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var clearTrigger: UUID

    var font: UIFont = UIFont.systemFont(ofSize: UIFont.systemFontSize)
    var textColor: UIColor = .label
    var backgroundColor: UIColor = .systemBackground

    func makeUIView(context: Context) -> UITextView {
        let textView = EdgeToEdgeTextView()

        textView.delegate = context.coordinator
        textView.layoutManager.allowsNonContiguousLayout = false // Prevents scroll glitching
        textView.font = font
        textView.textColor = textColor
        textView.backgroundColor = backgroundColor
        textView.text = text
        textView.textContainerInset = UIEdgeInsets(top: 0, left: 0, bottom: 100, right: 0)
        textView.keyboardDismissMode = .interactive // Swipe down to move the keyboard out of the way
        textView.alwaysBounceVertical = true // Allows swiping even when the text is too short to scroll

        if text.isEmpty {
            textView.becomeFirstResponder()
        }

        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        // The coordinator outlives this struct, so keep it pointed at the current text binding.
        // Otherwise, edits could be written to a previously displayed note.
        context.coordinator.parent = self

        // Avoid duplicate updates due to SwiftUI triggering updateUIView and UIKit triggering textViewDidChange
        if textView.font != font {
            textView.font = font
        }
        if textView.textColor != textColor {
            textView.textColor = textColor
        }
        if textView.backgroundColor != backgroundColor {
            textView.backgroundColor = backgroundColor
        }
        if textView.text != text {
            // Preserve selected range so cursor is reinserted at the correct position after updating
            let selectedRange = textView.selectedRange
            textView.text = text
            textView.selectedRange = selectedRange
        }
        if context.coordinator.lastClearTrigger != clearTrigger {
            textView.clear()
            context.coordinator.lastClearTrigger = clearTrigger
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UITextViewDelegate {
        var parent: TextView
        var lastClearTrigger: UUID

        init(_ parent: TextView) {
            self.parent = parent
            self.lastClearTrigger = parent.clearTrigger
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
        }
    }
}

/// Keeps text inside the left and right safe areas while the view itself, including its scroll bar, reaches the screen edges.
/// Scroll views only adjust for the top and bottom safe areas by default.
private class EdgeToEdgeTextView: UITextView {
    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        var insets = textContainerInset
        insets.left = safeAreaInsets.left
        insets.right = safeAreaInsets.right
        if textContainerInset != insets {
            textContainerInset = insets
        }
        super.layoutSubviews()
    }
}

extension TextView {
    func font(_ font: UIFont) -> TextView {
        var view = self
        view.font = font
        return view
    }

    func textColor(_ color: UIColor) -> TextView {
        var view = self
        view.textColor = color
        return view
    }

    func backgroundColor(_ color: UIColor) -> TextView {
        var view = self
        view.backgroundColor = color
        return view
    }
}

extension UITextView {
    @objc func clear() {
        // This approach clears the text while still allowing for undo functionality
        self.selectedRange = NSMakeRange(0, self.textStorage.length)
        self.insertText("")
    }

    @objc func doneEditing() {
        self.resignFirstResponder()
    }
}
