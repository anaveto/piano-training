/// Until the list has the pages of its bare titles.
extension PieceList {
    func page(title: String, composer: String) -> String? { works.first { $0.page != nil && $0.title == title && self.composer($0) == composer }?.page }
}
