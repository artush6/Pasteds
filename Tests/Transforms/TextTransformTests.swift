import Foundation

@main
struct TextTransformTests {
    static func main() {
        precondition(TextTransform.trimWhitespace.apply("  hi there \n  second  \n\n") == "hi there\nsecond")
        precondition(TextTransform.trimWhitespace.apply("clean") == nil, "Unchanged text is not offered")
        precondition(TextTransform.joinLines.apply("one\n  two\n\nthree") == "one two three")
        precondition(TextTransform.uppercase.apply("Mixed Case") == "MIXED CASE")
        precondition(TextTransform.lowercase.apply("Mixed Case") == "mixed case")
        precondition(TextTransform.titleCase.apply("hello big world") == "Hello Big World")
        precondition(TextTransform.formatJSON.apply(#"{"b":1,"a":[1,2]}"#) == "{\n  \"a\" : [\n    1,\n    2\n  ],\n  \"b\" : 1\n}")
        precondition(TextTransform.formatJSON.apply("not json") == nil && TextTransform.formatJSON.apply("42") == nil,
                     "Only objects and arrays count as JSON worth formatting")
        precondition(TextTransform.removeTracking.apply("https://shop.example/item?id=7&utm_source=mail&fbclid=abc")
                     == "https://shop.example/item?id=7")
        precondition(TextTransform.removeTracking.apply("See https://a.example/?utm_medium=x and https://b.example/p?q=1")
                     == "See https://a.example/ and https://b.example/p?q=1", "Links inside text are cleaned in place")
        precondition(TextTransform.removeTracking.apply("https://example.com/?page=2") == nil)
        print("PASS: trim, join lines, case changes, JSON formatting, link tracking removal, and unchanged-text detection")
    }
}
