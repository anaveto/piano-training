// plant FOLDER LIST FILE.swift[:LINES]...: puts faults into copies of the app's files, all of them at once and each of them asleep; Planted.swift beside this file wakes one of them. LIST gets a line for each:
// number, file, line, kind, code. LINES: only there, as 12-40,55. tools/faults.py builds and runs what comes out. Built against the parser of Swift's own that lies in Xcode.
//
// Left out: a condition of several that is not looked at, or a single one the wrong way round, and a call or an assignment that does not happen. Muter (github.com/muter-mutation-testing/muter) does the same by copies of
// the whole block, and leaves alone what stands between commas, which is how most conditions of this app are joined (measured on 31 December 2026: 2,984 of them).
import Foundation
import SwiftParser
import SwiftSyntax
import SwiftSyntaxBuilder

final class Planter: SyntaxRewriter {
    let file: String, lines: [ClosedRange<Int>]?, places: SourceLocationConverter
    static var number = 0, list: [String] = []

    init(_ file: String, _ tree: SourceFileSyntax, _ lines: [ClosedRange<Int>]?) {
        (self.file, self.lines, places) = (file, lines, SourceLocationConverter(fileName: file, tree: tree))
        super.init()
    }

    /// The next number, where faults are wanted there; the line may say why it has none: "no fault: REASON".
    private func next(_ kind: String, _ node: some SyntaxProtocol, as text: String? = nil) -> Int? {
        let line = places.location(for: node.positionAfterSkippingLeadingTrivia).line
        guard lines?.contains(where: { $0.contains(line) }) ?? true, !quiet.contains(line) else { return nil }
        Self.number += 1
        Self.list.append([String(Self.number), file, String(line), kind, (text ?? node.trimmedDescription).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(200).description].joined(separator: "\t"))
        return Self.number
    }
    lazy var quiet: Set<Int> = {
        let own = places.sourceLines
        return Set(own.indices.filter { own[$0].contains("no fault: ") }.map { $0 + 1 })
    }()

    private func call(_ name: String, _ number: Int, _ expression: ExprSyntax) -> ExprSyntax {
        ExprSyntax("Planted.\(raw: name)(\(raw: number), \(expression.trimmed))").with(\.leadingTrivia, expression.leadingTrivia).with(\.trailingTrivia, expression.trailingTrivia)
    }

    /// The parser gives operators and operands as one list. It is cut at `=` and at `? :`, which bind the least, and each piece at || and &&.
    override func visit(_ node: SequenceExprSyntax) -> ExprSyntax {
        var out: [ExprSyntax] = [], piece: [ExprSyntax] = []
        for part in node.elements {
            if part.is(AssignmentExprSyntax.self) || part.is(UnresolvedTernaryExprSyntax.self) || part.as(BinaryOperatorExprSyntax.self).map({ $0.operator.text.hasSuffix("=") && !["==", "!=", "<=", ">=", "===", "!==", "~="].contains($0.operator.text) }) == true {
                out += joined(piece, isAsked: part.is(UnresolvedTernaryExprSyntax.self)) + [deeper(part)]
                piece = []
            } else { piece.append(part) }
        }
        return ExprSyntax(node.with(\.elements, ExprListSyntax(out + joined(piece, isAsked: false))))
    }

    /// `isAsked`: it stands before `? :`.
    private func joined(_ parts: [ExprSyntax], isAsked: Bool) -> [ExprSyntax] {
        let names = parts.map { $0.as(BinaryOperatorExprSyntax.self)?.operator.text }
        guard names.contains("&&") || names.contains("||") else {
            guard isAsked, let first = parts.first, let number = next("turned round", first, as: parts.map(\.description).joined()) else { return parts.map(deeper) }
            return [call("turned", number, whole(parts))]
        }
        var out: [ExprSyntax] = [], own: [ExprSyntax] = [], before: String?
        func close(_ after: String?) {
            // Between && and || it belongs to the &&. The parts are looked through where they stand: put together anew they have no place in the file.
            let isAnd = before == "&&" || after == "&&", number = next(isAnd ? "left out" : "never", own[0], as: own.map(\.description).joined())
            out.append(number.map { call(isAnd ? "leftOut" : "never", $0, whole(own)) } ?? whole(own))
            own = []
        }
        for (index, part) in parts.enumerated() {
            if let name = names[index], name == "&&" || name == "||" {
                close(name)
                out.append(part)
                before = name
            } else { own.append(part) }
        }
        close(nil)
        return out
    }

    private func whole(_ parts: [ExprSyntax]) -> ExprSyntax {
        let new = parts.map(deeper)
        return new.count == 1 ? new[0] : ExprSyntax(SequenceExprSyntax(elements: ExprListSyntax(new)))
    }

    private func condition(_ expression: ExprSyntax, among others: Bool) -> ExprSyntax {
        // `while true` is none: with one the loop could end, and the function behind it would give nothing back.
        if expression.is(BooleanLiteralExprSyntax.self) { return expression }
        if let list = expression.as(SequenceExprSyntax.self), list.elements.contains(where: { $0.is(UnresolvedTernaryExprSyntax.self) || ["&&", "||"].contains($0.as(BinaryOperatorExprSyntax.self)?.operator.text) }) { return deeper(expression) }
        guard let number = next(others ? "left out" : "turned round", expression) else { return deeper(expression) }
        return call(others ? "leftOut" : "turned", number, deeper(expression))
    }

    /// What stands inside of it has conditions of its own: in a closure, in brackets.
    private func deeper(_ expression: ExprSyntax) -> ExprSyntax { visit(Syntax(expression)).as(ExprSyntax.self) ?? expression }

    /// What is only written into the log changes nothing for the player.
    override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax { node.calledExpression.trimmedDescription.hasPrefix("log.") ? ExprSyntax(node) : super.visit(node) }

    /// What is only drawn, or only on an iPad, is not in the tests' target.
    override func visit(_ node: IfConfigClauseSyntax) -> IfConfigClauseSyntax { node.condition?.trimmedDescription == "!RULES" ? node : super.visit(node) }

    override func visit(_ node: ConditionElementListSyntax) -> ConditionElementListSyntax {
        ConditionElementListSyntax(node.map { element in
            guard case let .expression(own) = element.condition else { return visit(Syntax(element)).cast(ConditionElementSyntax.self) }
            return element.with(\.condition, .expression(condition(own, among: node.count > 1)))
        })
    }

    /// A call or an assignment that stands by itself does not happen. Not the only line of a function or closure, which may be what it gives back, and none by which something gets its first value.
    override func visit(_ node: CodeBlockItemListSyntax) -> CodeBlockItemListSyntax {
        let gives = node.count == 1 && !isStatement(node)
        return CodeBlockItemListSyntax(node.map { item in
            guard case let .expr(own) = item.item, !gives, isEffect(own), !isBeginning(Syntax(node)), !isDrawn(Syntax(node)), let number = next("not done", own) else { return visit(Syntax(item)).cast(CodeBlockItemSyntax.self) }
            let text: StmtSyntax = "if Planted.done(\(raw: number)) { \(deeper(own).trimmed) }"
            return item.with(\.item, .stmt(text)).with(\.leadingTrivia, item.leadingTrivia).with(\.trailingTrivia, item.trailingTrivia)
        })
    }

    private func isEffect(_ expression: ExprSyntax) -> Bool {
        if let own = expression.as(TryExprSyntax.self) { return isEffect(own.expression) }
        if let own = expression.as(AwaitExprSyntax.self) { return isEffect(own.expression) }
        if let own = expression.as(FunctionCallExprSyntax.self) {
            let name = own.calledExpression.trimmedDescription
            return !name.hasPrefix("log.") && !name.hasPrefix("super.") && !["fatalError", "precondition", "assert", "print", "assertionFailure", "preconditionFailure"].contains(name)
        }
        guard let own = expression.as(SequenceExprSyntax.self) else { return false }
        return own.elements.contains { $0.is(AssignmentExprSyntax.self) || $0.as(BinaryOperatorExprSyntax.self).map { ["+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "&&=", "||="].contains($0.operator.text) } == true }
            && own.elements.first?.trimmedDescription != "_"
    }

    /// The block of an `if`, a loop, a `guard` or a `defer`: its only line gives nothing back, unless the whole is a value.
    private func isStatement(_ list: CodeBlockItemListSyntax) -> Bool {
        guard let block = list.parent?.as(CodeBlockSyntax.self), let owner = block.parent else { return false }
        if owner.is(ForStmtSyntax.self) || owner.is(WhileStmtSyntax.self) || owner.is(RepeatStmtSyntax.self) || owner.is(GuardStmtSyntax.self) || owner.is(DeferStmtSyntax.self) || owner.is(DoStmtSyntax.self) || owner.is(CatchClauseSyntax.self) { return true }
        if let own = owner.as(FunctionDeclSyntax.self) { return own.signature.returnClause == nil }
        return false
    }

    /// Inside of `init` a value may get its first value.
    private func isBeginning(_ node: Syntax) -> Bool {
        var at = node.parent
        while let own = at {
            if own.is(InitializerDeclSyntax.self) { return true }
            if own.is(FunctionDeclSyntax.self) || own.is(ClosureExprSyntax.self) { return assigns(node) }
            at = own.parent
        }
        return assigns(node)
    }
    /// `let a: Int; if b { a = 1 } else { a = 2 }`: somewhere above a name has no value yet. A `var` that may be nil is nil, a `let` is not.
    private func assigns(_ node: Syntax) -> Bool {
        var at: Syntax? = node
        while let own = at {
            if let list = own.as(CodeBlockItemListSyntax.self), list.contains(where: { item in
                guard let own = item.item.as(VariableDeclSyntax.self) else { return false }
                let isLet = own.bindingSpecifier.tokenKind == .keyword(.let)
                return own.bindings.contains { $0.initializer == nil && $0.accessorBlock == nil && (isLet || !($0.typeAnnotation?.type.trimmedDescription.hasSuffix("?") ?? false)) }
            }) { return true }
            if own.is(FunctionDeclSyntax.self) { return false }
            at = own.parent
        }
        return false
    }

    /// A view's body and what else is put together from its lines.
    private func isDrawn(_ node: Syntax) -> Bool {
        var at: Syntax? = node
        while let own = at {
            if let variable = own.as(VariableDeclSyntax.self) { return variable.bindings.contains { ["some View", "some Part", "some ToolbarContent"].contains($0.typeAnnotation?.type.trimmedDescription ?? "") } }
            if let function = own.as(FunctionDeclSyntax.self) { return function.signature.returnClause?.type.trimmedDescription.hasPrefix("some ") == true || !function.attributes.isEmpty && function.attributes.trimmedDescription.contains("Builder") }
            at = own.parent
        }
        return false
    }
}

var words = Array(CommandLine.arguments.dropFirst())
guard words.count >= 3 else { print("plant FOLDER LIST FILE.swift[:LINES]..."); exit(2) }
let folder = URL(fileURLWithPath: words.removeFirst()), list = words.removeFirst()
for word in words {
    let parts = word.split(separator: ":", maxSplits: 1).map(String.init), url = URL(fileURLWithPath: parts[0]), name = url.lastPathComponent
    let lines = parts.count < 2 ? nil : parts[1].split(separator: ",").map { own in
        let ends = own.split(separator: "-").compactMap { Int($0) }
        return ends[0]...ends[ends.count - 1]
    }
    let tree = Parser.parse(source: try String(contentsOf: url, encoding: .utf8)), planter = Planter(name, tree, lines)
    try planter.visit(Syntax(tree)).description.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
}
try (Planter.list.joined(separator: "\n") + "\n").write(toFile: list, atomically: true, encoding: .utf8)
print("\(Planter.number) faults in \(words.count) files")
