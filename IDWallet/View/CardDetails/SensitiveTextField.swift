import UIKit

class SensitiveTextField: UITextField {
    override func copy(_ sender: Any?) {
        guard let selectedTextRange, !selectedTextRange.isEmpty,
              let selectedText = text(in: selectedTextRange), !selectedText.isEmpty else {
            return
        }
        UIPasteboard.general.setSensitiveString(selectedText)
    }

    override func cut(_ sender: Any?) {
        guard let selectedTextRange, !selectedTextRange.isEmpty,
              let selectedText = text(in: selectedTextRange), !selectedText.isEmpty else {
            return
        }
        let range = NSRange(
            location: offset(from: beginningOfDocument, to: selectedTextRange.start),
            length: offset(from: selectedTextRange.start, to: selectedTextRange.end)
        )
        if #available(iOS 26, *),
           let shouldChange = delegate?.textField?(self, shouldChangeCharactersInRanges: [NSValue(range: range)], replacementString: "") {
            guard shouldChange else { return }
        } else {
            guard delegate?.textField?(self, shouldChangeCharactersIn: range, replacementString: "") != false else {
                return
            }
        }
        UIPasteboard.general.setSensitiveString(selectedText)
        deleteBackward()
    }
}
