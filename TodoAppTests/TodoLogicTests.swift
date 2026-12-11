import Foundation
import SwiftData
import Testing
@testable import TodoApp

struct TodoValidatorTests {
    @Test(arguments: ["  Đi chợ  ", "\nHọc Swift\n", "Viết test"])
    func trimsWhitespace(raw: String) {
        let expected = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(TodoValidator.normalizedTitle(raw) == expected)
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func rejectsEmpty(raw: String) {
        #expect(TodoValidator.normalizedTitle(raw) == nil)
    }

    @Test func rejectsTooLong() {
        let long = String(repeating: "a", count: TodoValidator.maxLength + 1)
        #expect(TodoValidator.normalizedTitle(long) == nil)
    }

    @Test func acceptsMaxLength() {
        let exact = String(repeating: "a", count: TodoValidator.maxLength)
        #expect(TodoValidator.normalizedTitle(exact) == exact)
    }
}

struct TodoFilterTests {
    private func makeItems() -> [TodoItem] {
        [
            TodoItem(title: "A", done: true),
            TodoItem(title: "B"),
            TodoItem(title: "C"),
        ]
    }

    @Test func allKeepsEverything() {
        #expect(TodoFilter.all.apply(to: makeItems()).map(\.title) == ["A", "B", "C"])
    }

    @Test func pendingKeepsUnfinished() {
        #expect(TodoFilter.pending.apply(to: makeItems()).map(\.title) == ["B", "C"])
    }

    @Test func doneKeepsFinished() {
        #expect(TodoFilter.done.apply(to: makeItems()).map(\.title) == ["A"])
    }
}

@MainActor
struct TodoPersistenceTests {
    @Test func insertThenFetch() throws {
        let container = try ModelContainer(
            for: TodoItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        context.insert(TodoItem(title: "Viết test"))
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<TodoItem>())
        #expect(fetched.map(\.title) == ["Viết test"])
        #expect(fetched.first?.done == false)
    }
}
