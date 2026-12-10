import Foundation

struct ClipGroup: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var color: GroupColor
    var clipIDs: [UUID] = []
}
