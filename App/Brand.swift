import Foundation

/// The product name lives in Config/Brand.xcconfig and arrives through Info.plist.
enum Brand {
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
    static let identifier = Bundle.main.bundleIdentifier ?? "app"
    static let serviceIdentifier = identifier + ".parser"
}
