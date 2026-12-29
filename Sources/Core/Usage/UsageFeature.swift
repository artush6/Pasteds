/// The features counted while sharing is on (see `UsageReporter`). The names are what PostHog shows, so renaming
/// one starts its count again. They never say what was pasted.
enum UsageFeature: String, CaseIterable {
    case openShelf = "open_shelf"
    case paste
    case pastePlain = "paste_plain"
    case pasteSeveral = "paste_several"
    case pasteOneByOne = "paste_one_by_one"
    case copy, drag, preview, edit
}
