import CryptoKit
import Foundation
import ImageIO
import UIKit

/// 统一图片加载器（TASK-016）：内存 + 磁盘两级缓存、降采样到显示尺寸、
/// 内存警告清内存缓存、磁盘上限 200MB（超了按最久未用清理）。
/// 只给头像和正文图片这类远程小图用；不做通用下载器。
/// actor：磁盘读写和缓存修剪都在 actor 内串行，不用另外加锁。
actor ImageLoader {
    static let shared = ImageLoader()

    /// 磁盘缓存上限 200MB；超了清到 80% 再写。
    private let maxDiskBytes = 200 * 1024 * 1024
    private let memoryCache = NSCache<NSURL, UIImage>()
    private let diskDirectory: URL

    init() {
        memoryCache.countLimit = 200
        memoryCache.totalCostLimit = 50 * 1024 * 1024
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        diskDirectory = caches.appendingPathComponent("ImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: diskDirectory, withIntermediateDirectories: true
        )
        // TASK-035：启动时也修剪一次（之前只在写入时修剪，长期不写就一直超限）。
        pruneDiskIfNeeded()
        // 内存警告清内存缓存（TASK-016）：磁盘缓存不动，下次再读。
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil, queue: nil
        ) { [weak self] _ in
            Task { await self?.clearMemoryCache() }
        }
    }

    /// 取一张远程图片：内存 → 磁盘 → 网络。URL 拼不出来、非 200 或
    /// 解不出来都返回 nil，调用方按下一来源继续试（头像的
    /// Gravatar → favicon 链就靠这个）。
    /// maxPixelSize：降采样到最长边这么多像素（头像传显示尺寸 ×2），
    /// 不传则原图。
    func image(for url: URL?, maxPixelSize: CGFloat? = nil) async -> UIImage? {
        guard let url else { return nil }
        if let cached = memoryCache.object(forKey: url as NSURL) {
            return cached
        }
        if let data = diskData(for: url),
           let image = Self.downsampled(data: data, maxPixelSize: maxPixelSize) {
            memoryCache.setObject(image, forKey: url as NSURL, cost: Self.memoryCost(of: image))
            touchDiskFile(for: url)
            return image
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let image = Self.downsampled(data: data, maxPixelSize: maxPixelSize)
            else { return nil }
            memoryCache.setObject(image, forKey: url as NSURL, cost: Self.memoryCost(of: image))
            writeDiskData(data, for: url)
            return image
        } catch {
            return nil
        }
    }

    /// 内存缓存的 cost（TASK-035）：不传 cost 时 totalCostLimit（50MB）
    /// 不生效，只剩 200 张的数量上限；按解码后的字节数算。
    private static func memoryCost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        return cgImage.bytesPerRow * cgImage.height
    }

    func clearMemoryCache() {
        memoryCache.removeAllObjects()
    }

    // MARK: - 降采样

    /// ImageIO 缩略图：只解到目标尺寸，不把原图全解进内存。
    private static func downsampled(data: Data, maxPixelSize: CGFloat?) -> UIImage? {
        guard let maxPixelSize else { return UIImage(data: data) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(
            source, 0, options as CFDictionary
        ) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    // MARK: - 磁盘缓存

    private func diskURL(for url: URL) -> URL {
        let hash = SHA256.hash(data: Data(url.absoluteString.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return diskDirectory.appendingPathComponent(hash)
    }

    private func diskData(for url: URL) -> Data? {
        try? Data(contentsOf: diskURL(for: url))
    }

    /// 读过就摸一下修改时间：修剪时按最久未用排。
    private func touchDiskFile(for url: URL) {
        try? FileManager.default.setAttributes(
            [.modificationDate: Date()], ofItemAtPath: diskURL(for: url).path
        )
    }

    private func writeDiskData(_ data: Data, for url: URL) {
        let target = diskURL(for: url)
        do {
            try data.write(to: target, options: .atomic)
        } catch {
            return
        }
        pruneDiskIfNeeded()
    }

    /// 超上限时按修改时间从旧往新删，删到 80% 为止。
    /// nonisolated：只读 let 常量（diskDirectory、maxDiskBytes）和
    /// FileManager，init 里（同步非隔离上下文）也要能调。
    private nonisolated func pruneDiskIfNeeded() {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(
            at: diskDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]
        ) else { return }
        var total = 0
        var entries: [(url: URL, size: Int, date: Date)] = []
        for file in files {
            guard let values = try? file.resourceValues(
                forKeys: [.fileSizeKey, .contentModificationDateKey]
            ), let size = values.fileSize, let date = values.contentModificationDate
            else { continue }
            total += size
            entries.append((file, size, date))
        }
        guard total > maxDiskBytes else { return }
        let limit = maxDiskBytes * 4 / 5
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            guard total > limit else { break }
            try? manager.removeItem(at: entry.url)
            total -= entry.size
        }
    }
}
