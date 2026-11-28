import Foundation

// Fork (FlowNet TV): the torrent HTTP server is removed with native torrent playback. Only the
// file-type helper that the Usenet stream server shares stays. See FORK.md.
enum TorrentStreamServer {
    nonisolated static func mimeType(for path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "mp4", "m4v": return "video/mp4"
        case "mkv": return "video/x-matroska"
        case "avi": return "video/x-msvideo"
        case "mov": return "video/quicktime"
        case "webm": return "video/webm"
        case "iso", "img": return "application/x-iso9660-image"
        default: return "application/octet-stream"
        }
    }
}
