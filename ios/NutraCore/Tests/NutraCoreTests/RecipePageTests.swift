import XCTest
@testable import NutraCore

final class RecipePageTests: XCTestCase {
    private func read(_ html: String) -> ImportedRecipe? { RecipePage.recipe(in: Data(html.utf8)) }
    private func script(_ json: String) -> String { "<html><head><script type=\"application/ld+json\">\(json)</script></head></html>" }

    func testJSONLD() throws {
        let recipe = try XCTUnwrap(read(script("""
        {"@context":"https://schema.org","@type":"Recipe","name":"Lentil &amp; Carrot Soup","recipeYield":"4 servings","image":"https://x.com/a.jpg",
         "recipeIngredient":["1 cup red lentils","2 carrots, <b>sliced</b>","&frac12; tsp salt","For the topping:",""],
         "recipeInstructions":[{"@type":"HowToStep","text":"Boil."}]}
        """)))
        XCTAssertEqual(recipe.name, "Lentil & Carrot Soup")
        XCTAssertEqual(recipe.servings, 4)
        XCTAssertEqual(recipe.lines, ["1 cup red lentils", "2 carrots, sliced", "½ tsp salt"])
    }

    func testWhereSitesPutIt() {
        let recipe = #"{"@type":["Recipe","NewsArticle"],"name":"Soup","recipeYield":["6","6 bowls"],"recipeIngredient":["1 onion"]}"#
        for json in [recipe, "[\(recipe)]", "{\"@graph\":[{\"@type\":\"WebPage\",\"name\":\"Site\"},\(recipe)]}",
                     "{\"@type\":\"WebPage\",\"mainEntity\":\(recipe)}", "<!-- \(recipe) -->", "/*<![CDATA[*/\(recipe)/*]]>*/",
                     recipe.replacingOccurrences(of: "\"Recipe\"", with: "\"http://schema.org/Recipe\"")] {
            XCTAssertEqual(read(script(json)), ImportedRecipe(name: "Soup", servings: 6, lines: ["1 onion"]), json)
        }
        XCTAssertNotNil(read(script("{\"@type\":\"Organization\"}") + script(recipe)), "a later block")
        XCTAssertNotNil(read(script("{broken") + script(recipe)))
        XCTAssertNotNil(read("<SCRIPT data-x='>' TYPE='application/ld+json; charset=utf-8'>\(recipe)</SCRIPT>"))
        XCTAssertEqual(read(script("{\"@type\":\"Recipe\",\"name\":\"Two\nlines\",\"recipeYield\":4,\"ingredients\":\"1 egg\\n2 cups milk\"}")),
                       ImportedRecipe(name: "Two lines", servings: 4, lines: ["1 egg", "2 cups milk"]), "a raw line break, a number, one text")
    }

    func testPagesWithoutARecipe() {
        for html in ["", "<html>", "1 cup flour", script("{\"@type\":\"Article\",\"name\":\"Soup\"}"), script("{\"@type\":\"Recipe\",\"name\":\"Soup\"}"),
                     script("{\"@type\":\"Recipe\",\"recipeIngredient\":[]}"), script("42"), script("null"), script("[[[[]]]]"),
                     "<script>{\"@type\":\"Recipe\",\"recipeIngredient\":[\"1 egg\"]}</script>", "<!-- " + script("{\"@type\":\"Recipe\",\"recipeIngredient\":[\"1 egg\"]}")] {
            XCTAssertNil(read(html), html)
        }
    }

    func testMicrodata() {
        let html = """
        <h1 itemprop="name">My blog</h1>
        <div itemscope itemtype="http://schema.org/Recipe">
          <div itemprop="author" itemscope itemtype="http://schema.org/Person"><span itemprop="name">Ann</span></div>
          <h2 class=big itemprop="name">Rye <i>bread</i></h2><meta itemprop="recipeYield" content="12 slices">
          <ul><li itemprop="recipeIngredient"><span>3 cups</span> <span>rye flour</span><li itemprop=ingredients>1 tsp salt</li></ul>
        </div>
        <div itemscope itemtype="http://schema.org/Recipe"><li itemprop="recipeIngredient">1 cat</li></div>
        """
        XCTAssertEqual(read(html), ImportedRecipe(name: "Rye bread", servings: 12, lines: ["3 cups rye flour", "1 tsp salt"]))
    }

    /// A page can hold anything: it must not crash, hang or get more than text into the app.
    func testHostilePages() throws {
        let deep = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
        XCTAssertNil(read(script(deep)))
        XCTAssertNil(read(script(String(repeating: "{\"@graph\":", count: 300) + "1" + String(repeating: "}", count: 300))))
        XCTAssertNil(read(String(repeating: "<", count: 1_000_000)))
        XCTAssertNil(read(String(repeating: "<a b=\"", count: 200_000)))
        XCTAssertNil(read(String(repeating: "<!--", count: 200_000)))
        XCTAssertNil(read("<script type=\"application/ld+json\">{\"@type\":\"Recipe\""))
        XCTAssertNil(read("<div itemtype=schema.org/Recipe>" + String(repeating: "<li itemprop=recipeIngredient>", count: 20_000)))
        XCTAssertNil(RecipePage.recipe(in: Data(count: RecipePage.maxBytes + 1)))
        XCTAssertNil(RecipePage.recipe(in: Data([0xFF, 0xFE, 0x3C, 0x00, 0xC3])))

        let many = (0..<500).map { "\"\($0) eggs\"" }.joined(separator: ",")
        let long = try XCTUnwrap(read(script("{\"@type\":\"Recipe\",\"name\":\"\(String(repeating: "x", count: 5000))\",\"recipeYield\":\"1e99\",\"recipeIngredient\":[\(many)]}")))
        XCTAssertEqual([long.lines.count, long.leftOut, long.name?.count], [100, 400, 120])
        XCTAssertNil(long.servings)

        let odd = try XCTUnwrap(read(script(#"{"@type":"Recipe","name":{"a":1},"recipeIngredient":[null,true,{"x":1},["1 egg"],"1 \u202Eegg\u200B\u0000\u0007 <script>alert(1)<\/script>","[a](https://evil.com)"]}"#)))
        XCTAssertNil(odd.name)
        XCTAssertTrue(odd.lines.contains("1 egg alert(1)"), "\(odd.lines)")
    }

    func testOtherCharacterSets() {
        let html = script(#"{"@type":"Recipe","name":"Crème","recipeIngredient":["1 egg"]}"#)
        XCTAssertEqual(RecipePage.recipe(in: html.data(using: .isoLatin1)!, charset: "ISO-8859-1")?.name, "Crème")
        XCTAssertEqual(RecipePage.recipe(in: Data(html.utf8), charset: "ISO-8859-1")?.name, "Crème", "the server is often wrong about it")
        XCTAssertEqual(RecipePage.recipe(in: html.data(using: .isoLatin1)!)?.lines, ["1 egg"])
    }

    func testServings() {
        for (text, servings) in [("4", 4), ("Serves 4", 4), ("4-6 servings", 4), ("Serves 4 to 6", 4), ("12 cookies", 12), ("2 dozen cookies", 24),
                                 ("1 loaf (12 slices)", 12), ("1 (9-inch) pie", 1), ("One 9-inch cake, serves 8", 8), ("Makes about 16", 16), ("4.0", 4)] {
            XCTAssertEqual(RecipePage.servings([text]), servings, text)
        }
        for text in ["", "a few", "0", "500 g", "2000 servings", "9-inch cake"] { XCTAssertNil(RecipePage.servings([text]), text) }
    }

    func testLinks() {
        func url(_ text: String) -> String? { RecipeLink.url(from: text)?.absoluteString }
        XCTAssertEqual(url("https://example.com/soup?id=3#comments"), "https://example.com/soup?id=3")
        XCTAssertEqual(url(" example.com/soup "), "https://example.com/soup")
        XCTAssertEqual(url("http://www.example.com/soup"), "https://www.example.com/soup", "never asked for without encryption")
        XCTAssertEqual(url("Try this soup! https://example.com/soup"), "https://example.com/soup")
        for bad in ["", "soup", "soup recipe", "ftp://example.com/a", "file:///etc/passwd", "javascript:alert(1)", "https://localhost/a", "https://router/a",
                    "https://192.168.0.1/a", "https://127.1/a", "https://[::1]/a", "https://printer.local/a", "https://nas.home.arpa/", "https://me:pw@example.com/",
                    "me@example.com", "https://example.com:8443/", "https://example.com/" + String(repeating: "a", count: 2000), "data:text/html,hi"] {
            XCTAssertNil(url(bad), bad)
        }
        XCTAssertFalse(RecipeLink.isAllowed(URL(string: "http://example.com")!), "nor after a redirect")
        XCTAssertEqual(RecipeLink.site(of: URL(string: "https://www.example.com/a")!), "example.com")
    }

    func testPastedText() {
        let full = ImportedRecipe(pasted: "Carrot soup\nServes 4\nA soup we love.\nIngredients\n• 6 carrots\n2 cups broth\n\nFor the topping:\n1 tbsp parsley\nInstructions\n1. Boil for 20 minutes.")
        XCTAssertEqual(full, ImportedRecipe(name: "Carrot soup", servings: 4, lines: ["• 6 carrots", "2 cups broth", "1 tbsp parsley"]))
        XCTAssertEqual(ImportedRecipe(pasted: "2 eggs\r\n1 cup milk\r\n1 serving protein powder").lines, ["2 eggs", "1 cup milk", "1 serving protein powder"])
        XCTAssertEqual(ImportedRecipe(pasted: "Pancakes\n\n2 eggs\n1 cup milk").name, "Pancakes")
        XCTAssertEqual(ImportedRecipe(pasted: "Pancakes\nMakes 8\n2 eggs").servings, 8)
        XCTAssertEqual(ImportedRecipe(pasted: "Mom's 7UP cake\nServes 8\n2 eggs").name, "Mom's 7UP cake")
        XCTAssertEqual(ImportedRecipe(pasted: "Mom's 7UP cake\nServes 8\n2 eggs").lines, ["2 eggs"])
        for first in ["2 cups flour", "½ cup sugar"] {
            XCTAssertEqual(ImportedRecipe(pasted: "\(first)\n\n2 eggs").lines, [first, "2 eggs"], "an ingredient, not a name")
        }
        let noName = ImportedRecipe(pasted: "Salt\n2 eggs")
        XCTAssertNil(noName.name, "it may be an ingredient")
        XCTAssertEqual(noName.lines, ["Salt", "2 eggs"])
        XCTAssertTrue(ImportedRecipe(pasted: " \n ").lines.isEmpty)
    }
}
