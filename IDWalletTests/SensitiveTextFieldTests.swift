import DependenciesTestSupport
import SQLiteData
import Testing
import UIKit
@testable import IDWallet

extension HostedTests {
    /// Copy and Cut read the clipboard lifetime from the settings. The copies' expiry is counted
    /// from now, since one already past takes them straight off the clipboard.
    @MainActor
    @Suite(
        "Sensitive text-field clipboard",
        .serialized,
        .dependencies {
            try $0.bootstrapUnlockedDatabase()
            $0.date.now = Date()
        }
    )
    struct SensitiveTextFieldTests {
        @Test func copyUsesOnlyTheUnicodeSelection() async throws {
            try await withField(SensitiveTextField()) { field in
                field.text = "Before 👩🏽‍💻 שלום after"
                try select("👩🏽‍💻 שלום", in: field)
                field.copy(nil)
                #expect(UIPasteboard.general.string == "👩🏽‍💻 שלום")
                #expect(field.text == "Before 👩🏽‍💻 שלום after")
            }
        }

        @Test func cutUsesTheExactUnicodeSelection() async throws {
            try await withField(SensitiveTextField()) { field in
                field.text = "Before 👩🏽‍💻 שלום after"
                try select("👩🏽‍💻 שלום", in: field)
                field.cut(nil)
                #expect(UIPasteboard.general.string == "👩🏽‍💻 שלום")
                #expect(field.text == "Before after")
            }
        }

        @Test(arguments: [false, true])
        func cutMatchesNativeEditingAndDelegateSemantics(allowChange: Bool) async throws {
            let native = try await cutResult(for: UITextField(), allowChange: allowChange)
            let sensitive = try await cutResult(for: SensitiveTextField(), allowChange: allowChange)
            #expect(sensitive.text == native.text)
            #expect(sensitive.clipboard == native.clipboard)
            #expect(sensitive.changes == native.changes)
            #expect(sensitive.ranges == native.ranges)
            #expect(sensitive.replacements == native.replacements)
            #expect(sensitive.text == (allowChange ? "Before after" : "Before 1234 after"))
        }

        @Test(arguments: [false, true])
        func cutMatchesNativeModernDelegateSemantics(allowChange: Bool) async throws {
            let native = try await modernCutResult(for: UITextField(), allowChange: allowChange)
            let sensitive = try await modernCutResult(for: SensitiveTextField(), allowChange: allowChange)
            #expect(sensitive.text == native.text)
            #expect(sensitive.clipboard == native.clipboard)
            #expect(sensitive.changes == native.changes)
            #expect(sensitive.ranges == native.ranges)
            #expect(sensitive.replacements == native.replacements)
            #expect(sensitive.text == (allowChange ? "Before after" : "Before 1234 after"))
        }

        @Test func modernDelegateTakesPrecedenceWithoutCallingLegacyDelegate() async throws {
            for field in [UITextField(), SensitiveTextField()] {
                try await withField(field) { field in
                    let observer = BothEditingObserver()
                    field.delegate = observer
                    field.text = "1234"
                    try select("1234", in: field)
                    UIPasteboard.general.string = "unchanged"
                    field.cut(nil)
                    #expect(field.text == "1234")
                    #expect(UIPasteboard.general.string == "unchanged")
                    #expect(observer.modernCalls == 1)
                    #expect(observer.legacyCalls == 0)
                }
            }
        }

        @Test func cutSupportsUndoAndRedo() async throws {
            try await withField(SensitiveTextField()) { field in
                field.text = "1234 5678"
                try select("5678", in: field)
                field.cut(nil)
                #expect(field.text == "1234")
                let undoManager = try #require(field.undoManager)
                #expect(undoManager.canUndo)
                undoManager.undo()
                #expect(field.text == "1234 5678")
                undoManager.redo()
                #expect(field.text == "1234")
            }
        }

        @Test func collapsedAndEmptySelectionsLeaveTextAndClipboardUntouched() async throws {
            try await withField(SensitiveTextField()) { field in
                for text in ["1234", ""] {
                    field.text = text
                    field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
                    UIPasteboard.general.string = "unchanged"
                    let changeCount = UIPasteboard.general.changeCount
                    field.copy(nil)
                    field.cut(nil)
                    #expect(field.text == text)
                    #expect(UIPasteboard.general.string == "unchanged")
                    #expect(UIPasteboard.general.changeCount == changeCount)
                }
            }
        }

        @Test func typingFieldPreservesEmptyBackspaceAndSensitiveCopy() async throws {
            try await withField(CardDetailsTypingField()) { field in
                let observer = EditingObserver()
                field.$didDeleteBackwardWhenEmpty.delegate(to: observer) { (observer, _) in
                    observer.emptyBackspaces += 1
                }
                field.text = "1234"
                try select("1234", in: field)
                field.cut(nil)
                #expect(field.text == "")
                #expect(UIPasteboard.general.string == "1234")
                #expect(observer.emptyBackspaces == 0)
                field.deleteBackward()
                #expect(observer.emptyBackspaces == 1)
            }
        }

        @Test func newFieldTitleAndValueUseSensitiveEditingAndUpdateTheDraft() async throws {
            let controller = CardDetailsNewFieldViewController(draft: CardDetailsNewFieldDraft(
                title: "Account number",
                value: CardDetailsValue.Piece(text: "1234 5678", sourceID: nil)
            ))
            let observer = DraftObserver()
            controller.$didAdd.delegate(to: observer) { (observer, _, draft) in
                observer.draft = draft
            }
            try await withController(controller) {
                let fields = textFields(in: controller.view)
                let title = try #require(fields.first { $0.placeholder == "Title" } as? SensitiveTextField)
                let value = try #require(fields.first { $0.placeholder == "Value" } as? SensitiveTextField)
                title.becomeFirstResponder()
                try select("Account ", in: title)
                title.cut(nil)
                #expect(UIPasteboard.general.string == "Account ")
                value.becomeFirstResponder()
                try select("5678", in: value)
                value.cut(nil)
                #expect(UIPasteboard.general.string == "5678")
                let addButton = try #require(controller.navigationItem.rightBarButtonItem)
                _ = controller.perform(addButton.action, with: addButton)
                #expect(observer.draft?.title == "number")
                #expect(observer.draft?.value?.text == "1234")
            }
        }

        private func cutResult(for field: UITextField, allowChange: Bool) async throws -> CutResult {
            try await withField(field) { field in
                let observer = EditingObserver()
                observer.allowChange = allowChange
                field.delegate = observer
                field.addTarget(observer, action: #selector(EditingObserver.changed), for: .editingChanged)
                field.text = "Before 1234 after"
                try select("1234", in: field)
                UIPasteboard.general.string = "unchanged"
                field.cut(nil)
                return CutResult(text: field.text, clipboard: UIPasteboard.general.string, changes: observer.changes,
                                 ranges: observer.ranges, replacements: observer.replacements)
            }
        }

        private func modernCutResult(for field: UITextField, allowChange: Bool) async throws -> CutResult {
            try await withField(field) { field in
                let observer = ModernEditingObserver()
                observer.allowChange = allowChange
                field.delegate = observer
                field.addTarget(observer, action: #selector(ModernEditingObserver.changed), for: .editingChanged)
                field.text = "Before 1234 after"
                try select("1234", in: field)
                UIPasteboard.general.string = "unchanged"
                field.cut(nil)
                return CutResult(text: field.text, clipboard: UIPasteboard.general.string, changes: observer.changes,
                                 ranges: observer.ranges, replacements: observer.replacements)
            }
        }

        private func select(_ text: String, in field: UITextField) throws {
            let range = ((field.text ?? "") as NSString).range(of: text)
            #expect(range.location != NSNotFound)
            let start = try #require(field.position(from: field.beginningOfDocument, offset: range.location))
            let end = try #require(field.position(from: start, offset: range.length))
            field.selectedTextRange = field.textRange(from: start, to: end)
        }

        private func withField<Field: UITextField, Result>(_ field: Field, operation: (Field) throws -> Result) async throws -> Result {
            let controller = UIViewController()
            controller.loadViewIfNeeded()
            controller.view.addSubview(field)
            field.frame = CGRect(x: 20, y: 120, width: 340, height: 44)
            return try await withController(controller) {
                field.becomeFirstResponder()
                return try operation(field)
            }
        }

        private func withController<Result>(_ controller: UIViewController, operation: () throws -> Result) async throws -> Result {
            try await TestSupport.shown(controller) { controller, window in
                controller.view.layoutIfNeeded()
                defer {
                    window.endEditing(true)
                    UIPasteboard.general.items = []
                }
                return try operation()
            }
        }

        private func textFields(in view: UIView) -> [UITextField] {
            (view as? UITextField).map { [$0] } ?? view.subviews.flatMap(textFields)
        }

        private struct CutResult {
            let text: String?
            let clipboard: String?
            let changes: Int
            let ranges: [NSRange]
            let replacements: [String]
        }

        private final class EditingObserver: NSObject, UITextFieldDelegate {
            var allowChange = true
            var changes = 0
            var ranges: [NSRange] = []
            var replacements: [String] = []
            var emptyBackspaces = 0

            @objc func changed() { changes += 1 }

            func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
                ranges.append(range)
                replacements.append(string)
                return allowChange
            }
        }

        private final class ModernEditingObserver: NSObject, UITextFieldDelegate {
            var allowChange = true
            var changes = 0
            var ranges: [NSRange] = []
            var replacements: [String] = []

            @objc func changed() { changes += 1 }

            func textField(_ textField: UITextField, shouldChangeCharactersInRanges ranges: [NSValue], replacementString string: String) -> Bool {
                self.ranges.append(contentsOf: ranges.map(\.rangeValue))
                replacements.append(string)
                return allowChange
            }
        }

        private final class BothEditingObserver: NSObject, UITextFieldDelegate {
            var modernCalls = 0
            var legacyCalls = 0

            func textField(_ textField: UITextField, shouldChangeCharactersInRanges ranges: [NSValue], replacementString string: String) -> Bool {
                modernCalls += 1
                return false
            }

            func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
                legacyCalls += 1
                return true
            }
        }

        private final class DraftObserver {
            var draft: CardDetailsNewFieldDraft?
        }
    }
}
