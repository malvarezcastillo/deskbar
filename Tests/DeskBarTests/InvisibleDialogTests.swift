import ApplicationServices
import Testing
@testable import DeskBar

struct InvisibleDialogTests {
    private let dialog = kAXDialogSubrole as String

    @Test
    func dialogMissingFromScreenIsSkipped() {
        #expect(WindowManager.isInvisibleDialog(
            subrole: dialog, windowID: 42, onScreenWindowIDs: [7], isMinimized: false, isAppHidden: false))
        #expect(WindowManager.isInvisibleDialog(
            subrole: dialog, windowID: nil, onScreenWindowIDs: [7], isMinimized: false, isAppHidden: false))
    }

    @Test
    func onScreenStandardMinimizedOrHiddenWindowsAreKept() {
        #expect(!WindowManager.isInvisibleDialog(
            subrole: dialog, windowID: 7, onScreenWindowIDs: [7], isMinimized: false, isAppHidden: false))
        #expect(!WindowManager.isInvisibleDialog(
            subrole: kAXStandardWindowSubrole as String, windowID: 42, onScreenWindowIDs: [],
            isMinimized: false, isAppHidden: false))
        #expect(!WindowManager.isInvisibleDialog(
            subrole: dialog, windowID: 42, onScreenWindowIDs: [], isMinimized: true, isAppHidden: false))
        #expect(!WindowManager.isInvisibleDialog(
            subrole: dialog, windowID: 42, onScreenWindowIDs: [], isMinimized: false, isAppHidden: true))
    }
}
