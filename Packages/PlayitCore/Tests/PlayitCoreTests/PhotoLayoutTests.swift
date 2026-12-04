import XCTest
import PlayitCore

final class PhotoLayoutTests: XCTestCase {
    func testAspectFitAndCenteredMargins() {
        let screen = CGSize(width: 400, height: 800)
        let image = PhotoLayout.fittedSize(image: CGSize(width: 4000, height: 3000), viewport: screen)
        XCTAssertEqual(image, CGSize(width: 400, height: 300))
        XCTAssertEqual(PhotoLayout.offset(focus: .zero, content: image, viewport: screen), CGPoint(x: 0, y: -250))
        XCTAssertEqual(PhotoLayout.fittedSize(image: .zero, viewport: screen), .zero)
    }

    func testRotationKeepsRelativeFocusAndClampsEdges() {
        let focus = PhotoLayout.focus(offset: CGPoint(x: 700, y: 50), content: CGSize(width: 1200, height: 900),
                                      viewport: CGSize(width: 400, height: 800))
        XCTAssertEqual(focus, CGPoint(x: 0.75, y: 0.5))
        let landscape = CGSize(width: 800, height: 400)
        let detail = CGSize(width: 1600, height: 1200)
        XCTAssertEqual(PhotoLayout.offset(focus: focus, content: detail, viewport: landscape), CGPoint(x: 800, y: 400))
        XCTAssertEqual(PhotoLayout.offset(focus: CGPoint(x: 1, y: 0), content: detail, viewport: landscape),
                       CGPoint(x: 800, y: 0))
    }
}
