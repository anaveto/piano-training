import Foundation
import Testing

/// "None of the Kawai books could be scanned and one of the Alfred books (Liszt exercises) couldn't be scanned either": what the camera saw of them, and which book comes of it.
@MainActor struct BookScanTests {
    init() { begin() }

    private let kawai = ["817388", "KPSZ-0500-R100", "Printed in Indonesia", "Not for Sale"], alfred = ["MOZART", "rly Advanced", "630", "$30.99 in USA", "38081 03263", "ISBN 0-7390-2212-1"]

    /// Some seconds before the camera, a picture each 0.7 s; what is found, one after the other. `known`: the numbers that the table has.
    private func scan(_ codes: [String], _ print: [String], known: Set<String> = [], seconds: Double = 5.6) -> [BookScan.Found] {
        var scan = BookScan { known.contains(BookNumber.plain($0)) ? $0 : nil }
        return stride(from: 0, to: seconds, by: 0.7).flatMap { at -> [BookScan.Found] in
            let now = Date(timeIntervalSince1970: at)
            return [codes.isEmpty ? nil : scan.see(codes: codes, now), scan.see(print: print, now)].compactMap { $0 }
        }
    }

    @Test func kawaisOwnBarcode() { #expect(scan(["817388"], kawai, known: ["817388"]).first == .book("817388", instead: nil)) }
    @Test func kawaisBarcodeWithARevisionBehindIt() { #expect(scan(["815737-R100"], ["KPSZ-0139", "815737-R100"], known: ["815737"]).first == .book("815737-R100", instead: nil)) }
    @Test func kawaisNumberInPrintBesideAnUnknownBarcode() { #expect(scan(["999999"], kawai, known: ["KPSZ0500"]).first == .book("KPSZ-0500-R100", instead: nil)) }
    @Test func alfredsShopBarcodeWithTheNumberOfTheBookInPrint() { #expect(scan(["0038081032634"], alfred).first == .book("9780739022122", instead: nil)) }
    @Test func alfredsShopBarcodeThatIsKnown() { #expect(scan(["0038081032634"], alfred, known: ["038081032634"]).first == .book("0038081032634", instead: nil)) }
    @Test func ofTwoBarcodesTheBooksOwn() { #expect(scan(["0073999830590", "9780793525560"], []).first == .book("9780793525560", instead: nil)) }
    @Test func aNumberInPrintWithoutABarcode() { #expect(scan([], ["Verlag", "ISMN 979-0-2018-0185-8"]).first == .book("9790201801858", instead: nil)) }

    /// Nobody knows it: its number is told once, so that the book goes in by hand.
    @Test func anUnknownBarcodeIsToldOnce() { #expect(scan(["817388"], kawai) == [.unknown("817388")]) }
    /// Not at the first look: the number of the book may stand beside it.
    @Test func anUnknownBarcodeIsNotToldAtOnce() { #expect(scan(["817388"], kawai, seconds: 1.5).isEmpty) }

    /// An advertisement at the back of a book.
    @Test(arguments: [["ISBN 0-7390-2212-1", "ISBN 0-7935-2556-X"], ["817388", "KPSZ-0500-R100"], ["$30.99 in USA", "Tel. 0 7390 2212 1"]]) func printThatSaysNothingClear(_ lines: [String]) {
        #expect(scan([], lines, known: ["817388", "KPSZ0500"]).isEmpty)
    }

    /// The shop's barcode had gone in first: the book takes its place, and the shop's barcode means that book from then on.
    @Test func theBooksNumberTakesThePlaceOfTheShops() {
        var scan = BookScan { _ in nil }
        for step in 0..<5 {
            let now = Date(timeIntervalSince1970: Double(step) * 0.7)
            _ = scan.see(codes: ["0073999830590"], now)
            _ = scan.see(print: [], now)
        }
        #expect(scan.see(codes: ["9780793525560"], Date(timeIntervalSince1970: 3.5)) == .book("9780793525560", instead: "0073999830590"))
        #expect(scan.see(codes: ["0073999830590"], Date(timeIntervalSince1970: 9)) == .book("9780793525560", instead: nil))
    }

    @Test(arguments: [("817388", "817388"), ("KPSZ-0500-R100", "KPSZ0500"), ("818189- R100", "818189"), ("0038081032634", "038081032634"), ("0 38081 03263 4", "038081032634"), ("0-7390-2212-1", "9780739022122"), ("kpsz 0087", "KPSZ0087"), ("M-2018-0185-8", "9790201801858"), ("", "")])
    func numbersAreComparedWithoutLinesAndRevisions(_ text: String, _ number: String) { #expect(BookNumber.plain(text) == number) }

    @Test(arguments: [("ISBN 0-7390-2212-1", ["9780739022122"]), ("ISBN-13: 978-0-7390-2212-2", ["9780739022122"]), ("ISBN 0-7390-22I2-1", ["9780739022122"]), ("9 780739 022122 53099", ["9780739022122"]), ("979-0-2018-0185-8", ["9790201801858"]), ("ISBN 0-7390-2212-2", []), ("38081 03263", []), ("KPSZ-0500-R100", [])])
    func numbersInPrint(_ line: String, _ numbers: [String]) { #expect(BookScan.numbers(line) == numbers) }
}
