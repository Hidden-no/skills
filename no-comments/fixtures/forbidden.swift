import Foundation

// 残った
/* 残った */
/// ドキュメント
func documented(name: String) -> String {
    return name
}

/** ブロック */
func blocked(name: String) -> String {
    return name
}

/**
 * 複数行
 */
func spread(name: String) -> String {
    return name
}

// TODO
// FIXME
// MARK: - Section
let value = 1 // 行末
//
/* */
// https://example.com/only-url
// see https://example.com/in-comment
/* https://example.com/block */
// 文中の swiftlint:disable line_length は指示ではない
// swiftformat:disable all
// swift-format-ignore
// periphery:ignore
// sourcery:inline
// swift-tools-version: 5.9 but then an essay

func greet(name: String) -> String {
    return name
}
