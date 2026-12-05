import ImageIO
import SwiftUI

struct PhotoGridView: View {
    let photoFilenames: [String]
    var onRemove: ((String) -> Void)?
    var onContextDelete: ((String) -> Void)?
    var makeExportItem: (String) -> PhotoLibraryExporter.Item = { PhotoLibraryExporter.Item(filename: $0) }

    @State private var presentedPhoto: PresentedPhoto?

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4)
    ]

    var body: some View {
        if photoFilenames.isEmpty {
            EmptyView()
        } else {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(photoFilenames, id: \.self) { filename in
                    thumbnail(for: filename)
                }
            }
            .fullScreenCover(item: $presentedPhoto) { photo in
                FullScreenPhotoView(item: makeExportItem(photo.id))
            }
        }
    }

    @ViewBuilder
    private func thumbnail(for filename: String) -> some View {
        let thumb = PhotoThumbnailView(filename: filename)
            .aspectRatio(1, contentMode: .fit)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if let onRemove {
                    Button {
                        onRemove(filename)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.5))
                    }
                    .padding(6)
                }
            }

        // Tappable when there's no inline X badge (i.e., outside the editor).
        let tappable = Group {
            if onRemove == nil {
                Button {
                    presentedPhoto = PresentedPhoto(id: filename)
                } label: {
                    thumb
                }
                .buttonStyle(.plain)
            } else {
                thumb
            }
        }

        if let onContextDelete {
            tappable.contextMenu {
                Button(role: .destructive) {
                    onContextDelete(filename)
                } label: {
                    Label("Delete Photo", systemImage: "trash")
                }
            }
        } else {
            tappable
        }
    }
}

private struct PresentedPhoto: Identifiable {
    let id: String
}

private struct FullScreenPhotoView: View {
    let item: PhotoLibraryExporter.Item
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView().tint(.white)
            }
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 4) {
                SaveToPhotosButton(item: item)
                    .disabled(image == nil)
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.5))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
            }
            .padding()
        }
        .task(id: item.filename) {
            image = await PhotoStorage.loadImageDetached(filename: item.filename)
        }
    }
}

struct PhotoThumbnailView: View {
    let filename: String
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle()
                        .fill(Color.theme(.fill))
                        .overlay {
                            Image(systemName: "photo")
                                .foregroundStyle(.theme(.textSecondary))
                        }
                }
            }
            .clipped()
            // clipped() only trims drawing. Without this, a scaledToFill
            // image's overflow still takes taps meant for the neighbouring
            // cell, e.g. the editor's remove button on the left column.
            .contentShape(Rectangle())
            .task(id: filename) {
                // Downsampled + cached decode off the main actor — a full-res
                // synchronous `loadImage` per grid cell stalls scrolling and
                // holds entire JPEGs in memory for thumbnail-sized views.
                image = await PhotoStorage.loadThumbnailDetached(filename: filename, maxDimension: 600)
            }
    }
}

// MARK: - Photo Storage

enum PhotoStorage {
    private static let thumbnailCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    private static var photosDirectory: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JournalPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileURL(for filename: String) -> URL {
        photosDirectory.appendingPathComponent(filename)
    }

    static func saveImage(_ image: UIImage) -> String? {
        let filename = UUID().uuidString + ".jpg"
        guard let data = image.jpegData(compressionQuality: 0.7) else { return nil }
        let url = photosDirectory.appendingPathComponent(filename)
        do {
            try data.write(to: url)
            return filename
        } catch {
            return nil
        }
    }

    static func loadImage(filename: String) -> UIImage? {
        let url = photosDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    /// Async wrapper that runs the full-size decode off the main actor.
    static func loadImageDetached(filename: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            loadImage(filename: filename)
        }.value
    }

    /// Decodes a downsampled UIImage from the saved JPEG without holding the
    /// full image in memory. `maxDimension` is in pixels — the longer side of
    /// the returned image will be at most this many pixels. Honors EXIF orientation.
    /// Results are memoized in an in-memory cache keyed by filename + maxDimension.
    static func loadThumbnail(filename: String, maxDimension: CGFloat) -> UIImage? {
        let key = "\(filename)|\(Int(maxDimension))" as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        let url = photosDirectory.appendingPathComponent(filename)
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        thumbnailCache.setObject(image, forKey: key)
        return image
    }

    /// Async wrapper that runs `loadThumbnail` off the main actor so the
    /// ImageIO decode never blocks UI rendering.
    static func loadThumbnailDetached(filename: String, maxDimension: CGFloat) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            loadThumbnail(filename: filename, maxDimension: maxDimension)
        }.value
    }

    /// The names of the photos on disk. Throws when the folder cannot be
    /// read, which is not the same as an empty one.
    static func storedFilenames() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: photosDirectory.path))
    }

    static func deleteImage(filename: String) {
        let url = photosDirectory.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: url)
        invalidateThumbnailCache(filename: filename)
    }

    private static func invalidateThumbnailCache(filename: String) {
        for dim in [120, 240, 400, 600, 800] {
            thumbnailCache.removeObject(forKey: "\(filename)|\(dim)" as NSString)
        }
    }

    /// Removes the entire JournalPhotos directory. Used by Settings → Clear All Data
    /// since SwiftData cascade-deletes the entries but can't reach the disk.
    static func deleteAll() {
        let dir = photosDirectory
        try? FileManager.default.removeItem(at: dir)
        thumbnailCache.removeAllObjects()
    }
}
