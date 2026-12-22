#!/usr/bin/env swift
// swift-tools-version: 5.9
//swift-tools-version:5.10.1
import Foundation

let url = "https://example.com/a"
let scheme = "http://example.com"
let slashes = "// not a comment"
let blockInString = "/* also */"
let rawURL = #"https://example.com/path//double"#
let multiline = """
see https://example.com
and // inside
/* block */
"""

// swiftlint:disable line_length
// swiftlint:enable line_length
// swiftlint:disable:next line_length
let nextLine = "ok"
let thisLine = "ok" // swiftlint:disable:this line_length
// swiftlint:disable:previous line_length
//swiftlint:disable line_length
/* swiftlint:disable line_length */
/* swiftlint:disable:next line_length */
let afterBlockNext = "ok"
// swiftlint:disable line_length - 入口
/* swiftlint:enable line_length - 入口 */
// swiftlint:disable no_comments
// swiftlint:enable no_comments
let inline = 1 /* swiftlint:disable:this line_length */
// swiftlint:disable all
// swiftlint:enable all

func greet(name: String) -> String {
    return name
}
