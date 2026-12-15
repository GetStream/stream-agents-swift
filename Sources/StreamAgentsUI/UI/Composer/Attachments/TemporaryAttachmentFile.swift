//
// Copyright © 2026 Stream.io Inc. All rights reserved.
//

import Foundation
import StreamCore
import UIKit

@available(iOS 15.0, macOS 12.0, *)
func writeAttachmentDataToTemporaryURL(_ data: Data) -> URL? {
    let fileManager = FileManager.default
    let fileURL = fileManager.temporaryDirectory.appendingPathComponent(
        "streamchat-attachment-\(UUID().uuidString).jpg"
    )
    
    let dataToWrite: Data
    if data.starts(with: [0xff, 0xd8]) {
        dataToWrite = data
    } else if let image = UIImage(data: data),
              let jpegData = image.jpegData(compressionQuality: 0.9) {
        dataToWrite = jpegData
    } else {
        return nil
    }
    
    do {
        try dataToWrite.write(to: fileURL, options: [.atomic])
        return fileURL
    } catch {
        log.error("Couldn't write a temporary attachment", error: error)
        return nil
    }
}

/// Copies of files picked from outside the app, which the composer can read until it removes
/// them.
@available(iOS 15.0, macOS 12.0, *)
enum TemporaryAttachmentCopy {
    /// A temporary copy of the file at `url`, such as one from the file picker, which can only be
    /// read while its security scope is open. Nil if it couldn't be copied.
    static func make(of url: URL) async -> AttachmentLocation? {
        let copy = await Task.detached(priority: .userInitiated) { () -> URL? in
            let isScoped = url.startAccessingSecurityScopedResource()
            defer {
                if isScoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent(
                "streamchat-attachment-\(UUID().uuidString)-\(url.lastPathComponent)"
            )
            do {
                try FileManager.default.copyItem(at: url, to: copy)
                return copy
            } catch {
                log.error("Couldn't copy a picked file", error: error)
                return nil
            }
        }.value
        return copy.map { AttachmentLocation(url: $0, isTemporary: true) }
    }
}
