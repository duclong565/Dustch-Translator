import CoreText
import SwiftUI
import WidgetKit

@main
struct VorleserWidgets: WidgetBundle {
    init() {
        if let font = Bundle.main.url(forResource: "VT323-Regular", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil)
        }
    }
    var body: some Widget {
        WordWidget()
        ArticleWidget()
    }
}
