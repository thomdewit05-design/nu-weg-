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
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if !search.suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(search.suggestions) { suggestion in
                        Button {
                            pick(suggestion)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: suggestion.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(verbatim: suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 14)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.top, 8)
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
