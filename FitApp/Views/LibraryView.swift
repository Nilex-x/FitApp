import SwiftData
import SwiftUI

struct LibraryView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var muscle: String?

    private func matches(_ name: String, _ muscles: [String]) -> Bool {
        (search.isEmpty || name.localizedStandardContains(search))
            && (muscle == nil || muscles.contains(muscle!))
    }

    var body: some View {
        // Les fiches déjà liées à un de mes exercices ne sont pas répétées.
        let used = Set(exercises.compactMap { Catalog.entry(forKey: $0.key)?.id })
        let mine = exercises.filter { matches($0.name, $0.muscles) }
        let others = Catalog.entries.filter { !used.contains($0.id) && matches($0.name, $0.muscles) }
        NavigationStack {
            List {
                if !mine.isEmpty {
                    Section("Mes exercices") {
                        ForEach(mine) { exercise in
                            NavigationLink {
                                ExerciseDetailView(exercise: exercise, entry: Catalog.entry(forKey: exercise.key))
                            } label: {
                                ExerciseRow(name: exercise.name, detail: exercise.muscles.joined(separator: ", "),
                                            entry: Catalog.entry(forKey: exercise.key))
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                Section("Bibliothèque (noms en anglais)") {
                    ForEach(others) { entry in
                        NavigationLink {
                            ExerciseDetailView(exercise: nil, entry: entry)
                        } label: {
                            ExerciseRow(name: entry.name, detail: entry.muscles.joined(separator: ", "), entry: entry)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Exercices")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Chercher")
            .toolbar {
                Menu {
                    Picker("Muscle", selection: $muscle) {
                        Text("Tous les muscles").tag(String?.none)
                        ForEach(Catalog.allMuscles, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                } label: {
                    Label(muscle ?? "Muscle", systemImage: "line.3.horizontal.decrease.circle")
                        .labelStyle(.titleAndIcon)
                }
            }
        }
    }
}

private struct ExerciseRow: View {
    let name: String
    let detail: String
    let entry: CatalogEntry?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = entry?.image(0) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "dumbbell").foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: 56, height: 44)
            .clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading) {
                Text(name).lineLimit(2)
                Text(detail).font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
            }
        }
    }
}
