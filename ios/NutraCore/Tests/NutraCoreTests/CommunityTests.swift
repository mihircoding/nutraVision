import XCTest
@testable import NutraCore

final class CommunityTests: XCTestCase {
  func testTopics() {
    XCTAssertEqual(CommunityTopic.all.prefix(4).map(\.title), ["General", "My journey", "Recipes", "Motivation"])
    XCTAssertEqual(CommunityTopic.all.count, 4 + ConditionCatalog.all.count - 1)
    XCTAssertEqual(Set(CommunityTopic.all.map(\.id)).count, CommunityTopic.all.count, "ids are unique")
    XCTAssertEqual(CommunityTopic.topic(id: "ckd").title, "Chronic kidney disease")
    XCTAssertEqual(CommunityTopic.topic(id: "from a newer version"), .general)
  }

  func testCrisisSupportIsOffered() {
    for text in ["I want to die", "Some days I WANT TO\nDIE.", "I don't want to be here anymore", "I don’t want to live", "thinking about self-harm",
                 "I've been making myself throw up", "suicidal again", "I keep starving myself, and nobody knows"] {
      XCTAssertTrue(CrisisSupport.isNeeded(text), text)
    }
  }

  func testOrdinaryPostsDontShowIt() {
    for text in ["", "I lost 5 lb!", "I'm dying to try this soup", "My diet is hard but I go on", "Cut the onions yourself", "Diet soda every day",
                 "I spurge on dessert sometimes", "My kidney numbers got worse and I'm scared"] {
      XCTAssertFalse(CrisisSupport.isNeeded(text), text)
    }
  }
}
