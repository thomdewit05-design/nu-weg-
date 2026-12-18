import SwiftUI

/// Zoekveld voor een adres met suggesties tijdens het typen.
struct PlaceSearchField: View {
    let prompt: LocalizedStringKey
    var biasPoint: GeoPoint?
    let onPick: (PlaceSearchService.ResolvedPlace) -> Void

    @State private var search = PlaceSearchService()
    @State private var resolving = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(prompt, text: $search.query)
                    .textContentType(.fullStreetAddress)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($focused)
                if resolving || search.isSearching {
                    ProgressView()
                } else if !search.query.isEmpty {
                    Button {
                        search.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Wis zoekveld"))
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 5)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .strokeBorder(focused ? Color.accentColor : Color.primary.opacity(0.05), lineWidth: focused ? 2 : 1)
            )
            .animation(.easeInOut(duration: 0.2), value: focused)

            if !search.suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(search.suggestions) { suggestion in
                        Button {
                            pick(suggestion)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "mappin.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.accentColor.opacity(0.85))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: suggestion.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    if !suggestion.subtitle.isEmpty {
                                        Text(verbatim: suggestion.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 11)
                            .padding(.horizontal, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if suggestion.id != search.suggestions.last?.id {
                            Divider().padding(.leading, 52)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                .padding(.top, 10)
            }
        }
        .onAppear {
            if let biasPoint { search.bias(around: biasPoint) }
        }
    }

    private func pick(_ suggestion: PlaceSearchService.Suggestion) {
        resolving = true
        Task {
            let place = await search.resolve(suggestion)
            resolving = false
            if let place {
                focused = false
                search.query = ""
                onPick(place)
            }
        }
    }
}
