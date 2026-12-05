import SwiftUI

struct PhotoFeedGrid: View {
    let items: [PhotoFeedItem]
    let now: Date
    let onTap: (PhotoFeedItem) -> Void

    private let spacing: CGFloat = 2

    private var hero: PhotoFeedItem? { items.first }
    private var followers: [PhotoFeedItem] { Array(items.dropFirst()) }
    private var heroFollowersTopRow: [PhotoFeedItem] { Array(followers.prefix(2)) }
    private var rest: [PhotoFeedItem] { Array(followers.dropFirst(2)) }

    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    var body: some View {
        VStack(spacing: spacing) {
            if let hero {
                heroRow(hero: hero, followers: heroFollowersTopRow)
            }
            if !rest.isEmpty {
                LazyVGrid(columns: columns, spacing: spacing) {
                    ForEach(rest) { item in
                        cell(item)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func heroRow(hero: PhotoFeedItem, followers: [PhotoFeedItem]) -> some View {
        GeometryReader { geo in
            let cellSize = (geo.size.width - spacing * 2) / 3
            HStack(alignment: .top, spacing: spacing) {
                heroCell(hero, size: cellSize * 2 + spacing)
                VStack(spacing: spacing) {
                    if let first = followers.first {
                        cell(first).frame(width: cellSize, height: cellSize)
                    } else {
                        Color.clear.frame(width: cellSize, height: cellSize)
                    }
                    if followers.count > 1 {
                        cell(followers[1]).frame(width: cellSize, height: cellSize)
                    } else {
                        Color.clear.frame(width: cellSize, height: cellSize)
                    }
                }
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
    }

    @ViewBuilder
    private func heroCell(_ item: PhotoFeedItem, size: CGFloat) -> some View {
        Button { onTap(item) } label: {
            PhotoThumbnailView(filename: item.filename)
                .frame(width: size, height: size)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topLeading) {
                    if isFromToday(item) {
                        Text("NEW")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.65), in: Capsule())
                            .padding(6)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func cell(_ item: PhotoFeedItem) -> some View {
        Button { onTap(item) } label: {
            PhotoThumbnailView(filename: item.filename)
                .aspectRatio(1, contentMode: .fill)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private func isFromToday(_ item: PhotoFeedItem) -> Bool {
        Calendar.current.isDate(item.date, inSameDayAs: now)
    }
}
