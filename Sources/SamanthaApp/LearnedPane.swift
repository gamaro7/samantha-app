import SamanthaCore
import SamanthaSession
import SwiftUI

struct LearnedPane: View {
    struct Draft: Identifiable {
        let id = UUID()
        var lesson: Lesson.ID?
        var when: String
        var how: String
    }

    let model: AppModel
    @Bindable var preferences: Preferences
    @State private var lessons: [Lesson]?
    @State private var troubles: [History.Trouble]?
    @State private var draft: Draft?
    @State private var isForgetting = false
    private let isPicture: Bool
    private var she: String { model.status.profile.pronouns.subject }
    private var her: String { model.status.profile.pronouns.object }

    init(model: AppModel, preferences: Preferences, lessons: [Lesson]? = nil, troubles: [History.Trouble]? = nil) {
        (self.model, self.preferences, isPicture) = (model, preferences, lessons != nil)
        (_lessons, _troubles) = (State(initialValue: lessons), State(initialValue: troubles))
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $preferences.values.learns) {
                    Text("Learn from what \(she) does")
                    Text("When a task works, \(she) keeps the steps, so next time \(she) knows which app and which way you mean")
                }
            }
            Section {
                if lessons?.isEmpty != false {
                    Text("Nothing yet. Say “Remember that my list is the Shopping note in Notes”, or add one here.").foregroundStyle(.secondary)
                }
                ForEach(lessons ?? []) { lesson in
                    LabeledContent {
                        HStack {
                            Button("Edit") { draft = Draft(lesson: lesson.id, when: lesson.when, how: lesson.how) }
                            Button("Forget", role: .destructive) { Task { await model.forget(lesson: lesson.id) } }
                        }
                    } label: {
                        Text("“\(lesson.when)”")
                        Text(lesson.how).foregroundStyle(.primary)
                        Text("\(lesson.isTaught ? "Taught" : "Learned") \(lesson.at.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
            } header: {
                Text("What \(she) knows")
            } footer: {
                HStack {
                    Button("Add…") { draft = Draft(when: "", how: "") }
                    Spacer()
                    Button("Forget All…") { isForgetting = true }.disabled(lessons?.isEmpty != false)
                }
            }
            Section("Didn’t work lately") {
                if troubles?.isEmpty != false {
                    Text("Nothing failed in the last week.").foregroundStyle(.secondary)
                }
                ForEach(troubles ?? []) { trouble in
                    LabeledContent {
                        Button("Teach \(her.capitalized)…") { draft = Draft(when: trouble.said, how: "") }
                    } label: {
                        Text("“\(trouble.said)”")
                        Text(trouble.problem.isEmpty ? trouble.step : "\(trouble.step): \(trouble.problem)")
                        Text(trouble.at.formatted(date: .abbreviated, time: .shortened))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .task(id: model.pastChanged) {
            guard !isPicture else { return }
            (lessons, troubles) = (await model.lessons.all, await model.troubles())
        }
        .sheet(item: $draft) { draft in
            LessonEditor(draft: draft, pronouns: model.status.profile.pronouns) { when, how in Task { await model.teach(draft.lesson, when: when, how: how) } }
        }
        .alert("Forget everything \(she) learned?", isPresented: $isForgetting) {
            Button("Forget All", role: .destructive) { Task { await model.forget(lesson: nil) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("What you taught \(her) and the ways \(she) learned are deleted. Your history stays.")
        }
    }
}

private struct LessonEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var when: String
    @State private var how: String
    private let isNew: Bool
    private let pronouns: Pronouns
    private let save: (String, String) -> Void

    init(draft: LearnedPane.Draft, pronouns: Pronouns, save: @escaping (String, String) -> Void) {
        (_when, _how, isNew, self.pronouns, self.save) = (State(initialValue: draft.when), State(initialValue: draft.how), draft.lesson == nil, pronouns, save)
    }

    private var isFilled: Bool { [when, how].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "Teach \(pronouns.object.capitalized)" : "Edit What \(pronouns.subject.capitalized) Knows").font(.headline)
            Form {
                TextField("When you say", text: $when, prompt: Text("text Ana"))
                TextField("\(pronouns.subject.capitalized) does", text: $how, prompt: Text("use WhatsApp"), axis: .vertical).lineLimit(2...4)
            }
            Text("A hint for finding the right app and steps. It never changes what \(pronouns.subject) asks you first.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(when, how)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isFilled)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
