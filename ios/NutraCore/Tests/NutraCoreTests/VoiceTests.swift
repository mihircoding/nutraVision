import XCTest
@testable import NutraCore

final class VoiceTests: XCTestCase {
func testParse() {
  let cases: [(String, VoiceCommand)] = [("Hey, scan this", .scan), ("What’s this?", .scan), ("what am I eating", .scan),
    ("add it to dinner", .add(.dinner)), ("log it", .add(nil)), ("yeah", .add(nil)), ("no thanks", .skip), ("cancel", .skip),
    ("I know that", .none), ("how am I doing?", .status), ("calories left", .status), ("stop glasses mode", .exit),
    ("stop scanning", .exit), ("stop scan", .exit), ("Stop hands-free scan", .exit), ("Stop. Scan this.", .scan), ("", .none),
    ("Don't add it", .skip), ("do not log that", .skip), ("that's wrong", .skip), ("I don't know, what is this?", .scan),
    ("Edit.", .unclear), ("edit that", .none)]
  for (s, c) in cases { XCTAssertEqual(VoiceCommand.parse(s), c, s) }
}
func testRefusalsNeverLog() {
  for s in ["I won't add that", "never add it", "not add it", "can't add that", "I didn't say add it", "never mind", "nah",
            "cancel the scan", "skip this scan", "no, don't scan", "don't add the scan", "I don't want to scan", "no, not lunch"] {
    XCTAssertEqual(VoiceCommand.parse(s), .skip, s)
  }
  for s in ["No, scan this", "Wrong. Scan it again", "I don't know, scan this", "scan"] { XCTAssertEqual(VoiceCommand.parse(s), .scan, s) }
  XCTAssertEqual(VoiceCommand.parse("add the scan"), .add(nil))
}
func testMealsYesAndAmounts() {
  for s in ["add it to dinner not lunch", "not lunch, add it to dinner", "add it to lunch, no wait"] {
    XCTAssertEqual(VoiceCommand.parse(s), s.hasSuffix("wait") ? .skip : .add(.dinner), s)
  }
  XCTAssertEqual(VoiceCommand.parse("add it to lunch I mean dinner"), .add(.dinner))
  for s in ["yes", "Yes please", "yeah, to lunch", "yes, that's right"] {
    XCTAssertEqual(VoiceCommand.parse(s), .add(s.contains("lunch") ? .lunch : nil), s)
  }
  for s in ["Yeah I had a long day", "yes I know"] { XCTAssertEqual(VoiceCommand.parse(s), .none, s) }
  for s in ["add half of it", "add two servings", "add it twice", "log 2 of them"] { XCTAssertEqual(VoiceCommand.parse(s), .addAmount, s) }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .addAmount) == (.awaitingConfirm, [.speak(SpokenText.setAmount)]))
  XCTAssertTrue(VoiceFlow.next(.idle, .addAmount) == (.idle, [.speak(SpokenText.nothingPending)]))
}
func testVagueWordsNeitherSaveNorDiscard() {
  for s in ["I'm not sure", "Not yet", "I can't hear you", "did you add it", "should I add it", "can I add it", "no problem"] {
    XCTAssertEqual(VoiceCommand.parse(s), .none, s)
  }
  for s in ["Why not, add it", "no problem, add it", "can you add it", "yes go ahead", "Yeah, sounds good", "yes, save it", "save it",
            "add all three", "add all 3 items", "add the quarter pounder"] {
    XCTAssertEqual(VoiceCommand.parse(s), .add(nil), s)
  }
  XCTAssertEqual(VoiceCommand.parse("Yes, for dinner tonight"), .add(.dinner))
  for s in ["remove it from the log", "delete that from my log", "take it off the log", "don't", "I don't want it", "cancel scan",
            "skip scan", "delete the scan"] {
    XCTAssertEqual(VoiceCommand.parse(s), .skip, s)
  }
  XCTAssertEqual(VoiceCommand.parse("add it without the rice"), .addAmount)
}
func testPartOfAPlateIsNeverSavedAsTheWhole() {
  for s in ["add everything but the fries", "add all but the rice", "leave out the fries and add it", "add only the rice", "add some of it"] {
    XCTAssertEqual(VoiceCommand.parse(s), .addAmount, s)
  }
  XCTAssertEqual(VoiceCommand.parse("add nothing"), .skip)
  XCTAssertEqual(VoiceCommand.parse("log out"), .none)
  XCTAssertEqual(VoiceCommand.parse("just add it"), .add(nil))
}
func testTwoCommandsInOneBreath() {
  for s in ["not that scan this", "Skip this. Scan this."] { XCTAssertEqual(VoiceCommand.parse(s), .scan, s) }
  for s in ["skip this scan", "cancel that scan", "don't scan this"] { XCTAssertEqual(VoiceCommand.parse(s), .skip, s) }
  for s in ["Add it and scan this", "Yes. Scan this.", "add that, scan this"] { XCTAssertEqual(VoiceCommand.parse(s), .addThenScan(nil), s) }
  XCTAssertEqual(VoiceCommand.parse("Add it to lunch. Scan this."), .addThenScan(.lunch))
  XCTAssertEqual(VoiceCommand.parse("Add half and scan this"), .addAmount)
  XCTAssertEqual(VoiceCommand.parse("add the last scan"), .add(nil))
  for s in ["Skip. Scan this.", "Cancel, scan again", "Nah, scan this", "Don't add it. Scan this."] { XCTAssertEqual(VoiceCommand.parse(s), .scan, s) }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .addThenScan(.lunch)) == (.analyzing, [.log(.lunch), .captureAndAnalyze]))
  XCTAssertTrue(VoiceFlow.next(.idle, .addThenScan(nil)) == (.analyzing, [.captureAndAnalyze]))
}
func testTheMealRuledOutIsNeverUsed() {
  for s in ["Add it to dinner instead of lunch", "add it to dinner rather than lunch", "instead of lunch add it to dinner"] {
    XCTAssertEqual(VoiceCommand.parse(s), .add(.dinner), s)
  }
  XCTAssertEqual(VoiceCommand.parse("Add it, not for lunch"), .whichMeal)
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .whichMeal) == (.awaitingConfirm, [.speak(SpokenText.whichMeal)]))
}
func testSmallAmountsAskInsteadOfSavingEverything() {
  for s in ["add a few bites", "add a little", "add a bit of it", "add part of it", "add ten grams", "add a hundred grams", "add seven",
            "add just the rice", "add it minus the rice"] {
    XCTAssertEqual(VoiceCommand.parse(s), .addAmount, s)
  }
}
func testAddAndStopInOneBreathKeepsTheFood() {
  for s in ["Add it and stop scanning", "add it then exit", "Yes. Stop scanning."] { XCTAssertEqual(VoiceCommand.parse(s), .addThenExit(nil), s) }
  XCTAssertEqual(VoiceCommand.parse("add it to lunch and stop scanning"), .addThenExit(.lunch))
  XCTAssertEqual(VoiceCommand.parse("add half and stop scanning"), .addAmount)
  for s in ["don't add it, stop scanning", "skip it and exit"] { XCTAssertEqual(VoiceCommand.parse(s), .exit, s) }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .addThenExit(.lunch)) == (.idle, [.log(.lunch), .stop]))
  XCTAssertTrue(VoiceFlow.next(.idle, .addThenExit(nil)) == (.idle, [.stop]))
  XCTAssertTrue(VoiceFlow.next(.analyzing, .addThenExit(nil)) == (.idle, [.stop]))
}
func testStopping() {
  for s in ["stop the scan", "stop scan please", "Stop.", "quit", "close"] { XCTAssertEqual(VoiceCommand.parse(s), .exit, s) }
  for s in ["close to dinner time", "stop it"] { XCTAssertEqual(VoiceCommand.parse(s), .none, s) }
}
/// What Apple's speech recognition made of synthesized voices saying the commands.
func testMishearingsSeenWithRealRecognition() {
  XCTAssertEqual(VoiceCommand.parse("Add it and stop spanning."), .addThenExit(nil))
  for s in ["Edit and stop scanning.", "At it end stop scanning.", "Added, then stop scanning."] {
    XCTAssertEqual(VoiceCommand.parse(s), .unclearThen(.exit), s)
  }
  for s in ["Edit and scan this.", "Added and scan this."] { XCTAssertEqual(VoiceCommand.parse(s), .unclearThen(.scan), s) }
  for s in ["added to dinner", "Added it to my dinner.", "edit to dinner"] { XCTAssertEqual(VoiceCommand.parse(s), .unclearMeal(.dinner), s) }
  XCTAssertEqual(VoiceCommand.parse("Stop spanning."), .exit)
  XCTAssertEqual(VoiceCommand.parse("And half of it."), .addAmount)
  for s in ["I looked at it", "at it again", "and then we left", "edit the list", "added to the list", "I scanned this already"] {
    XCTAssertEqual(VoiceCommand.parse(s), .none, s)
  }
}
func testUnclearCommandsAskOnlyWhenFoodIsWaiting() {
  for c in [VoiceCommand.unclear, .unclearThen(.exit), .unclearThen(.scan)] {
    XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, c) == (.awaitingConfirm, [.speak(SpokenText.unclear)]), "\(c)")
  }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .unclearMeal(.dinner)) == (.awaitingConfirm, [.speak(SpokenText.unclear(.dinner))]))
  XCTAssertTrue(VoiceFlow.next(.idle, .unclearMeal(.dinner)) == (.idle, []))
  XCTAssertTrue(VoiceFlow.next(.idle, .unclearThen(.exit)) == (.idle, [.stop]))
  XCTAssertTrue(VoiceFlow.next(.idle, .unclearThen(.scan)) == (.analyzing, [.captureAndAnalyze]))
  XCTAssertEqual(VoiceCommand.parse("Yes to dinner"), .add(.dinner))  // the answer it asks for
}
func testAnotherGuessThatSavesIsNotDropped() {
  let cases: [([String], VoiceCommand)] = [
    (["and it and stop scanning", "add it and stop scanning"], .unclearThen(.exit)), (["scan this", "add it and scan this"], .unclearThen(.scan)),
    (["add it and stop scanning", "don't add it and stop scanning"], .unclear), (["add it and stop scanning"], .addThenExit(nil)),
    (["stop scanning", "stop spanning"], .exit), (["had at stop", "added to dinner"], .unclear)]
  for (s, c) in cases { XCTAssertEqual(VoiceCommand.parse(alternatives: s), c, "\(s)") }
}
func testSavingInOtherWords() {
  for s in ["save it please", "yup"] { XCTAssertEqual(VoiceCommand.parse(s), .add(nil), s) }
  XCTAssertEqual(VoiceCommand.parse("save it to dinner"), .add(.dinner))
  XCTAssertEqual(VoiceCommand.parse("save it for later"), .none)
}
func testMisheardAndNaturalCommands() {
  for s in ["can this", "Scanned this", "skin this", "hey, can this please", "scan these", "take a picture", "Can you take a photo of this?", "Skipped. Scan this."] {
    XCTAssertEqual(VoiceCommand.parse(s), .scan, s)
  }
  for s in ["What's in this?", "how many calories is this", "How many calories are in this", "how many calories"] { XCTAssertEqual(VoiceCommand.parse(s), .describe, s) }
  for s in ["how many calories do I have left", "how many calories did I eat this morning"] { XCTAssertEqual(VoiceCommand.parse(s), .status, s) }
  for s in ["skipped", "skip it"] { XCTAssertEqual(VoiceCommand.parse(s), .skip, s) }
  for s in ["help", "What can I say?", "NutraVision, do the thing"] { XCTAssertEqual(VoiceCommand.parse(s), .help, s) }
  for s in ["repeat", "say that again please"] { XCTAssertEqual(VoiceCommand.parse(s), .repeatLast, s) }
  for s in ["add it two lunch", "add it to launch", "add it for lunch"] { XCTAssertEqual(VoiceCommand.parse(s), .add(.lunch), s) }
  XCTAssertEqual(VoiceCommand.parse("add two lunch"), .addAmount)
}
func testBackgroundTalkDoesNothing() {
  for s in ["can this wait", "I had it yesterday", "she can help me move", "take a picture of us", "Hey Meta, take a picture", "Hey Meta, add it",
            "look at it", "how many calories does an egg have", "don't take a picture"] {
    XCTAssertEqual(VoiceCommand.parse(s), .none, s)
  }
}
func testSoundingLikeAddAsksInsteadOfSaving() {
  for s in ["at it", "Added", "had it", "ad it", "log in"] { XCTAssertEqual(VoiceCommand.parse(s), .unclear, s) }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .unclear) == (.awaitingConfirm, [.speak(SpokenText.unclear)]))
  XCTAssertTrue(VoiceFlow.next(.idle, .unclear) == (.idle, []))
  XCTAssertTrue(VoiceFlow.next(.analyzing, .unclear) == (.analyzing, []))
}
func testAlternatives() {
  let cases: [([String], VoiceCommand)] = [
    ([], .none), (["add it"], .add(nil)), (["add it", "edit", "at it", "Add it."], .add(nil)), (["add it to lunch", "add it"], .add(.lunch)),
    (["add it", "don't add it"], .unclear), (["add it", "did you add it"], .unclear), (["add it", "add half"], .unclear),
    (["yes", "yes", "no"], .unclear), (["add it to lunch", "add it to dinner"], .whichMeal), (["add it", "add it to dinner"], .whichMeal),
    (["add it", "hey meta add it"], .none),
    (["had at", "add it"], .unclear), (["skit", "skip"], .skip), (["skit", "skip", "add it"], .unclear), (["scandal", "scan this"], .scan),
    (["we were talking", "we could scan this thing tomorrow"], .none), (["existing", "exit"], .unclear), (["don't add it", "add it"], .skip),
    (["hello there", "hello their"], .none)]
  for (s, c) in cases { XCTAssertEqual(VoiceCommand.parse(alternatives: s), c, "\(s)") }
}
func testOnlyCommandsThatSaveNothingActEarly() {
  for s in VoiceCommand.phrases + ["Scan this", "skip", "yes", "add it", "log it", "okay scan this"] where VoiceCommand.isComplete(s) {
    switch VoiceCommand.parse(s) {
    case .add, .addThenScan, .addAmount, .none: XCTFail(s)
    default: break
    }
  }
  XCTAssertTrue(VoiceCommand.isComplete("Okay, scan this"))
  for s in ["add it", "yes", "don't", "scan this no"] { XCTAssertFalse(VoiceCommand.isComplete(s), s) }
  for s in VoiceCommand.phrases { XCTAssertNotEqual(VoiceCommand.parse(s), .none, s) }
}
func testAskingAndRepeatingKeepTheScan() {
  XCTAssertTrue(VoiceFlow.next(.idle, .describe) == (.analyzing, [.captureAndAnalyze]))
  for c in [VoiceCommand.describe, .repeatLast] { XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, c) == (.awaitingConfirm, [.repeatLast])) }
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .help) == (.awaitingConfirm, [.speak(SpokenText.helpPending)]))
  XCTAssertTrue(VoiceFlow.next(.idle, .help) == (.idle, [.speak(SpokenText.helpIdle)]))
}
func testBareYes() {
  for s in ["yeah", "Yes, sounds good"] { XCTAssertTrue(VoiceCommand.isBareYes(s), s) }
  for s in ["add it", "yes, save it", "no", "hello", "edit"] { XCTAssertFalse(VoiceCommand.isBareYes(s), s) }
}
func testReadyNamesAnotherMicrophone() {
  XCTAssertEqual(SpokenText.ready(otherMic: nil), "Ready. Say scan this when you're looking at your food.")
  XCTAssertTrue(SpokenText.ready(otherMic: "iPhone").contains("listening through iPhone instead"))
}
func testGlassesMic() {
  for s in ["Ray-Ban Meta", "Ray-Ban | Meta 0A1B", "RB Meta 00K2", "Oakley Meta HSTN"] { XCTAssertTrue(GlassesMic.matches(s), s) }
  for s in ["Sam's AirPods Pro", "Metal Box", "CAR MULTIMEDIA"] { XCTAssertFalse(GlassesMic.matches(s, deviceNames: ["", "Shades"]), s) }
  XCTAssertTrue(GlassesMic.matches("Shades", deviceNames: ["Shades"]))
}
func testFlow() {
  XCTAssertTrue(VoiceFlow.next(.idle, .scan) == (.analyzing, [.captureAndAnalyze]))
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .scan) == (.analyzing, [.discard, .captureAndAnalyze]))
  XCTAssertTrue(VoiceFlow.next(.analyzing, .add(nil)) == (.analyzing, []))
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .add(.lunch)) == (.idle, [.log(.lunch)]))
  XCTAssertTrue(VoiceFlow.next(.idle, .add(nil)) == (.idle, [.speak(SpokenText.nothingPending)]))
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .skip) == (.idle, [.discard, .speak(SpokenText.skipped)]))
  XCTAssertTrue(VoiceFlow.next(.idle, .skip) == (.idle, []))
  XCTAssertTrue(VoiceFlow.next(.idle, .status) == (.idle, [.speakStatus]))
  XCTAssertTrue(VoiceFlow.next(.analyzing, .status) == (.analyzing, []))
  XCTAssertTrue(VoiceFlow.next(.awaitingConfirm, .exit) == (.idle, [.discard, .stop]))
  XCTAssertTrue(VoiceFlow.next(.idle, .none) == (.idle, []))
}
func testSpokenText() {
  let v = Verdict(level: .notRecommended, reasons: [VerdictReason(severity: .bad, text: "High sodium, 1100 mg, 73% of your daily limit")])
  XCTAssertEqual(SpokenText.scanResult(itemNames: ["Chicken Caesar salad"], total: Nutrients(kcal: 470.4, proteinG: 33.6), lowConfidence: false, verdict: v, conditionName: "Hypertension (DASH)"),
    "Chicken Caesar salad, about 470 calories and 34 grams of protein. Not recommended for your Hypertension plan: high sodium, 1100 mg, 73% of your daily limit. Say add it or skip.")
  XCTAssertEqual(SpokenText.scanResult(itemNames: ["Rice", "Beans"], total: Nutrients(kcal: 400, proteinG: 15), lowConfidence: true, verdict: Verdict(level: .goodFit, reasons: []), conditionName: nil),
    "I think this is 2 items, about 400 calories and 15 grams of protein. Good fit. Say add it or skip.")
  XCTAssertEqual(SpokenText.scanResult(itemNames: ["Rice", "Beans", "Salsa"], total: Nutrients(kcal: 520, proteinG: 18), lowConfidence: false, verdict: Verdict(level: .goodFit, reasons: []), conditionName: nil),
    "3 items, about 520 calories and 18 grams of protein. Good fit. Say add it or skip.")
  XCTAssertEqual(SpokenText.added(consumedKcal: 1240, goalKcal: 2000), "Added. 1240 of 2000 calories today.")
  XCTAssertEqual(SpokenText.status(consumedKcal: 1030, goalKcal: 2000, closestLimit: ("Sodium", 85)), "You have 970 calories left today. Sodium is at 85% of your limit.")
  XCTAssertEqual(SpokenText.status(consumedKcal: 2120, goalKcal: 2000, closestLimit: nil), "You're 120 calories over today's goal.")
}
func testMissingNutrients() {
  XCTAssertNil(MissingNutrients.note([]))
  XCTAssertEqual(MissingNutrients.note(["sodium"]), "No sodium listed for this food, so check the label if it has one.")
  XCTAssertEqual(MissingNutrients.note(["carbs", "saturated fat", "sodium", "carbs"]),
    "No carbs, saturated fat or sodium listed for this food, so check the label if it has one.")
  XCTAssertEqual(SpokenText.scanResult(itemNames: ["Soup"], total: Nutrients(kcal: 90, proteinG: 3), lowConfidence: false,
    verdict: Verdict(level: .goodFit, reasons: []), conditionName: nil, missing: ["sodium"]),
    "Soup, about 90 calories and 3 grams of protein. Good fit. No sodium listed for this food, so check the label if it has one. Say add it or skip.")
}
}
