import Foundation

public enum KeywordFlag: Sendable {
  case gluten, highFodmap, pregnancyAvoid, eoeTriggers, alcohol, rawShellfish, highPotassium, softCheese, oats

  // ponytail: word-start keyword match — misses unnamed ingredients and fused compounds like "wholewheat".
  public var keywords: [String] {
    switch self {
    case .gluten:
      return ["bread", "pasta", "wheat", "flour", "bagel", "pizza", "cracker", "cake", "cookie", "beer",
              "barley", "rye", "couscous", "noodle", "tortilla", "spaghetti", "macaroni", "lasagna", "ravioli",
              "fettuccine", "linguine", "penne", "orzo", "gnocchi", "ramen", "udon", "croissant", "pretzel", "pastry", "pastries",
              "donut", "doughnut", "biscuit", "waffle", "crouton", "panko", "sandwich", "seitan", "soy sauce",
              "malt", "bulgur", "semolina", "farro", "spelt", "muffin", "bun", "toast", "pita", "naan", "baguette",
              "ciabatta", "focaccia", "brioche", "brownie", "dumpling", "vermicelli", "pancake", "hamburger", "cheeseburger",
              "stuffing", "flatbread", "burrito", "quesadilla", "nugget", "hot dog", "corn dog", "scone", "quiche", "danish", "tempura",
              "wonton", "egg roll", "spring roll", "strudel", "teriyaki", "batter", "crumb", "gravy", "gravies", "cereal", "granola",
              "graham", "durum", "kamut", "triticale", "matzo", "wholewheat", "wholemeal", "cupcake", "cheesecake", "shortcake",
              "cornbread", "gingerbread", "shortbread", "sourdough", "dough", "empanada", "samosa", "pierogi", "calzone", "churro",
              "cannoli", "eclair", "éclair", "gyoza", "potsticker", "crepe", "crêpe", "filo", "phyllo", "tiramisu", "schnitzel", "katsu",
              "fried chicken", "fish stick", "fish finger", "meatloaf", "panini", "chow mein", "lo mein", "hoisin", "surimi",
              "tabbouleh", "tabouli"]
    case .highFodmap:
      return ["onion", "garlic", "bean", "lentil", "chickpea", "apple", "pear", "mango", "watermelon",
              "wheat", "milk", "ice cream", "honey", "leek", "shallot", "hummus", "cauliflower", "asparagus", "artichoke",
              "mushroom", "cashew", "pistachio", "peach", "plum", "apricot", "nectarine", "cherry", "cherries"]
    case .pregnancyAvoid:
      // Alcohol, raw animal foods and smoked fish are checked in `matches`.
      return ["sushi", "sashimi", "unpasteurized", "deli", "salami", "pâté", "swordfish",
              "king mackerel", "shark", "tilefish", "marlin", "orange roughy", "bigeye", "pate", "prosciutto",
              "ceviche", "carpaccio", "tartare", "lox", "bologna", "mortadella", "luncheon", "cold cut", "alfalfa sprout",
              // The FDA advises against these even when made from pasteurized milk.
              "queso fresco", "queso blanco", "requeson", "requesón", "panela cheese"]
    case .eoeTriggers:
      // The six foods most often removed: milk, wheat, egg, soy, nuts, fish and shellfish.
      return ["milk", "cheese", "yogurt", "yoghurt", "butter", "cream", "latte", "egg", "omelet", "mayonnaise",
              "wheat", "bread", "pasta", "bagel", "pizza", "cracker", "noodle", "tortilla", "soy", "tofu", "edamame",
              "peanut", "almond", "walnut", "cashew", "pecan", "pistachio", "hazelnut", "fish", "salmon", "tuna",
              "cod", "shrimp", "prawn", "crab", "lobster", "sushi", "clam", "oyster", "scallop", "mussel", "anchov",
              "sardine", "trout", "tilapia", "halibut", "mozzarella", "cheddar", "parmesan", "ricotta", "whey", "custard",
              "cake", "cookie", "muffin", "pastry", "pastries", "croissant", "spaghetti", "macaroni", "lasagna", "ramen",
              "tempeh", "miso", "macadamia"]
    case .alcohol:
      return ["beer", "beers", "ale", "lager", "stout", "wine", "wines", "champagne", "prosecco", "vodka", "whiskey",
              "whisky", "bourbon", "tequila", "rum", "gin", "brandy", "cognac", "liquor", "liqueur", "sake",
              "margarita", "mojito", "martini", "sangria", "daiquiri", "colada", "schnapps", "vermouth", "absinthe", "soju",
              "mead", "ipa", "chardonnay", "merlot", "cabernet", "sauvignon", "riesling", "pinot"]
    case .rawShellfish:
      return []  // all in `matches`
    case .highPotassium:
      // Over 200 mg in a small fruit or half a cup, from NIDDK's "Potassium: Tips for People with Chronic Kidney Disease",
      // and the common dishes made of them. Dates are in `matches`.
      return ["apricot", "banana", "cantaloupe", "nectarine", "kiwi", "prune", "orange", "raisin", "avocado", "guacamole",
              "bean", "broccoli", "potato", "fries", "hash brown", "pumpkin", "spinach", "split pea", "lentil", "tomato",
              "marinara", "salsa", "salt substitute"]
    case .softCheese:
      return ["brie", "camembert", "feta", "blue cheese", "gorgonzola", "roquefort", "stilton"]
    case .oats:
      return ["oat"]
    }
  }

  /// Words that start like a keyword but aren't the food ("eggplant" isn't egg, "butternut" isn't butter).
  private var exceptions: [String] {
    switch self {
    case .eoeTriggers: return ["eggplant", "butternut"]
    case .gluten: return ["maltodextrin", "maltitol", "pitaya", "bunch", "bunless", "toasted"]
    case .highFodmap: return ["pearl"]
    case .pregnancyAvoid: return ["delici", "delicata", "delight"]
    case .softCheese: return ["brief"]
    case .alcohol, .rawShellfish, .highPotassium, .oats: return []
    }
  }

  /// Phrases that hold a keyword but are harmless. Only the phrase is ignored, not the rest of the name:
  /// "vodka and ginger ale" is still alcohol.
  private var harmless: [String] {
    switch self {
    case .alcohol: return ["root beer", "ginger beer", "ginger ale"]
    case .gluten: return ["root beer", "ginger beer", "ginger ale", "spaghetti squash", "buckwheat pancake", "hamburger patt", "hamburger meat",
                           "beef burger patt", "burrito bowl", "lettuce wrap"]
    case .highFodmap:
      return ["green bean", "beans snap green", "vanilla bean", "coffee bean", "lactose free milk", "almond milk",
              "rice milk", "coconut milk", "cherry tomato", "bean sprout"]
    case .eoeTriggers: return ["rice cake"]
    case .highPotassium:
      // Canned apricots, tangerines and raw greens are on the sheet's lower list or under its limit.
      return ["green bean", "beans snap green", "vanilla bean", "coffee bean", "jelly bean", "bean sprout", "apricots canned",
              "canned apricot", "mandarin orange", "orange roughy", "orange soda", "orange bell pepper", "orange pepper",
              "peppers bell orange", "peppers sweet orange", "pumpkin spice", "potato starch", "potato bread", "potato bun", "potato roll",
              "spinach raw", "raw spinach", "baby spinach", "broccoli raw", "raw broccoli"]
    case .pregnancyAvoid, .rawShellfish, .softCheese, .oats: return []
    }
  }

  /// Where `phrase` first appears in `words`; each of its words may be the start of a longer one.
  private static func firstRange(of phrase: String, in words: [String]) -> Range<Int>? {
    let parts = phrase.split(separator: " ")
    guard !parts.isEmpty, words.count >= parts.count else { return nil }
    return (0...(words.count - parts.count))
      .first { i in parts.indices.allSatisfy { words[i + $0].hasPrefix(parts[$0]) } }
      .map { $0..<($0 + parts.count) }
  }

  /// Whole words, singular or plural.
  private static func contains(_ words: [String], anyOf list: [String]) -> Bool {
    words.contains { list.contains($0) || ($0.hasSuffix("s") && list.contains(String($0.dropLast()))) }
  }

  /// `foodName` is one food, or one per line: a word that clears one food must not clear the others on the plate.
  public func matches(_ foodName: String) -> Bool {
    let foods = foodName.split(whereSeparator: \.isNewline)
    if foods.count > 1 { return foods.contains { matches(String($0)) } }
    let n = foodName.lowercased()
    if self == .gluten && ["gluten-free", "gluten free", "grain-free", "grain free"].contains(where: n.contains) { return false }
    var words = n.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
      .map(String.init)
      .filter { word in !exceptions.contains { word.hasPrefix($0) } }
    let text = words.joined(separator: " ")
    for phrase in harmless {
      while let range = Self.firstRange(of: phrase, in: words) { words.removeSubrange(range) }
    }
    let shellfish = ["shellfish", "oyster", "clam", "mussel", "scallop", "shrimp"]
    // USDA names call every fresh fruit and vegetable "raw"; only animal foods are a problem.
    let isRaw = words.contains("raw") && !text.contains("mushroom")  // "Mushrooms, oyster, raw"
    switch self {
    case .alcohol:
      let none = ["vinegar", "non alcoholic", "nonalcoholic", "alcohol free", "dealcoholized"]
      if none.contains(where: { text.contains($0) }) { return false }
      // Whole words: "rump" isn't rum and "ginger" isn't gin.
      return Self.contains(words, anyOf: keywords)
        || ["hard cider", "hard seltzer", "hard lemonade"].contains { Self.firstRange(of: $0, in: words) != nil }
    case .rawShellfish:
      return isRaw && Self.contains(words, anyOf: shellfish)
    case .pregnancyAvoid:
      if KeywordFlag.alcohol.matches(foodName) { return true }
      let animal = ["fish", "salmon", "tuna", "beef", "chicken", "turkey", "pork", "lamb", "egg", "milk", "cheese",
                    "crab", "lobster", "squid", "octopus", "veal", "duck"]
      if isRaw && Self.contains(words, anyOf: animal + shellfish) { return true }
      if words.contains("smoked") && Self.contains(words, anyOf: ["fish", "salmon", "trout", "mackerel", "whitefish"]) { return true }
    case .gluten:
      if Self.contains(words, anyOf: ["ale", "lager", "stout", "ipa", "pie", "tart", "wrap", "roll"]) { return true }
      if Self.contains(words, anyOf: ["burger"]) && !n.contains("bunless") { return true }
    case .highPotassium:
      if Self.contains(words, anyOf: ["date"]) { return true }
    case .eoeTriggers:
      // Wheat, by the names gluten goes by; the grains and drinks without wheat aren't a trigger.
      let wheatless = ["beer", "ale", "lager", "stout", "ipa", "barley", "rye", "malt", "malted", "roll", "gravy", "cereal"]
      if KeywordFlag.gluten.matches(words.joined(separator: " ")) && !Self.contains(words, anyOf: wheatless) { return true }
    case .highFodmap, .softCheese, .oats:
      break
    }
    return keywords.contains { Self.firstRange(of: $0, in: words) != nil }
  }
}

public struct Condition: Identifiable, Sendable {
  public let id: String
  public let name: String
  public let icon: String
  public let proteinPct: Double
  public let carbsPct: Double
  public let fatPct: Double
  public let sodiumMg: Double
  public let satFatPctMax: Double
  public let fiberG: Double
  public let summary: String
  public let recommend: [String]
  public let avoid: [String]
  public let flag: KeywordFlag?
  public let samplePlan: [PlanMeal]

  public init(id: String, name: String, icon: String, proteinPct: Double, carbsPct: Double, fatPct: Double,
              sodiumMg: Double, satFatPctMax: Double, fiberG: Double, summary: String,
              recommend: [String], avoid: [String], flag: KeywordFlag? = nil, samplePlan: [PlanMeal]) {
    self.id = id
    self.name = name
    self.icon = icon
    self.proteinPct = proteinPct
    self.carbsPct = carbsPct
    self.fatPct = fatPct
    self.sodiumMg = sodiumMg
    self.satFatPctMax = satFatPctMax
    self.fiberG = fiberG
    self.summary = summary
    self.recommend = recommend
    self.avoid = avoid
    self.flag = flag
    self.samplePlan = samplePlan
  }
}

public enum ConditionCatalog {
  public static func condition(id: String) -> Condition {
    all.first { $0.id == id } ?? all[0]
  }

  /// Said on a condition's page when its advice is wrong for someone who also has kidney disease; nil otherwise.
  public static func potassiumWarning(for id: String, profileConditions: [String]) -> String? {
    guard id != "ckd", profileConditions.contains("ckd"),
          condition(id: id).recommend.contains(where: { $0.localizedCaseInsensitiveContains("potassium-rich") }) else { return nil }
    return "You also have kidney disease. Don't add potassium-rich foods unless your kidney doctor or dietitian says to."
  }

  /// Everything on a condition's page that is wrong for this person, who has other conditions or is under 18.
  public static func warnings(for id: String, profileConditions: [String], isUnder18: Bool = false) -> [String] {
    let others = Set(profileConditions).subtracting([id])
    var out = [potassiumWarning(for: id, profileConditions: profileConditions)].compactMap { $0 }
    if others.contains("ckd"), ["bodybuilding", "weight_loss", "liver"].contains(id) {
      out.append("You also have kidney disease. Don't eat more protein unless your kidney doctor or dietitian says to.")
    }
    if others.contains("celiac"), condition(id: id).recommend.contains(where: { text in
      ["barley", "whole grain"].contains { text.localizedCaseInsensitiveContains($0) }
    }) {
      out.append("You also have celiac disease. Choose only gluten-free grains: barley, wheat and rye have gluten, and so can oats.")
    }
    if id == "weight_loss" {
      if others.contains("pregnancy") {
        out.append("Don't cut calories to lose weight while you're pregnant. Ask your doctor or midwife what you need.")
      } else if isUnder18 {
        out.append("Don't cut calories on your own while you're still growing. Talk to your doctor first.")
      }
    }
    return out
  }

  /// "No condition" (`general`) only ever stands alone: it is dropped once a real condition is present and
  /// used when none is. New profiles start as ["general"], so without this a first pick became the
  /// second entry and never the primary.
  public static func normalized(_ ids: [String]) -> [String] {
    var seen = Set<String>()
    let real = ids.filter { $0 != "general" && seen.insert($0).inserted }
    return real.isEmpty ? ["general"] : real
  }

  /// The primary condition: the first real one picked, else `general`.
  public static func primaryId(_ ids: [String]) -> String { normalized(ids)[0] }

  /// Taps one condition in a multi-select list. Picking "No condition" clears the others.
  public static func toggling(_ id: String, in ids: [String]) -> [String] {
    if id == "general" { return ["general"] }
    var result = normalized(ids).filter { $0 != "general" }
    if let i = result.firstIndex(of: id) { result.remove(at: i) } else { result.append(id) }
    return normalized(result)
  }

  private static let diabetesSummary = "Focus on low glycemic index foods. Monitor carbohydrate intake carefully - aim for 45-60 g per meal. Consistent meal timing is critical."
  private static let diabetesRecommend = [
    "Choose low glycemic index foods (GI < 55)",
    "Aim for 45-60 g carbohydrates per meal",
    "Include fiber-rich foods to slow glucose absorption",
    "Eat regular, consistent meals",
    "Choose lean proteins",
    "Include non-starchy vegetables freely",
    "Monitor blood sugar before and after meals",
  ]
  private static let diabetesAvoid = [
    "White bread, white rice, refined pasta",
    "Sugary beverages and fruit juices",
    "Candy, cake, and pastries",
    "High-sugar cereals",
    "Sweetened dairy products",
  ]
  private static let heartSummary = "DASH or Mediterranean diet approach. Strictly limit sodium and saturated fats. Increase potassium, omega-3 fatty acids, and fiber."
  private static let heartRecommend = [
    "Follow DASH or Mediterranean diet principles",
    "Increase omega-3 fatty acids (salmon, walnuts, flaxseed)",
    "Choose potassium-rich foods (bananas, sweet potatoes)",
    "Eat 7-9 servings of fruits and vegetables daily",
    "Choose whole grains over refined grains",
    "Include legumes 4 times per week",
    "Use olive oil instead of butter",
  ]
  private static let heartAvoid = [
    "Saturated fats (red meat, full-fat dairy)",
    "Trans fats (partially hydrogenated oils)",
    "High-sodium processed and canned foods",
    "Excessive alcohol",
    "Fried foods",
  ]

  public static let all: [Condition] = [
    Condition(
      id: "general", name: "No condition", icon: "fork.knife",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 28,
      summary: "Follow a balanced diet with whole foods, lean proteins, complex carbohydrates, and healthy fats.",
      recommend: [
        "Eat a variety of colorful fruits and vegetables",
        "Choose whole grains over refined grains",
        "Limit processed foods and added sugars",
        "Stay hydrated with water",
        "Maintain regular meal times",
      ],
      avoid: ["Excessive processed foods", "Trans fats", "Added sugars in large quantities"],
      samplePlan: SamplePlans.base),
    Condition(
      id: "t2_diabetes", name: "Type 2 diabetes", icon: "drop.fill",
      proteinPct: 25, carbsPct: 40, fatPct: 35, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: diabetesSummary, recommend: diabetesRecommend, avoid: diabetesAvoid,
      samplePlan: SamplePlans.diabetes),
    Condition(
      id: "t1_diabetes", name: "Type 1 diabetes", icon: "drop.fill",
      proteinPct: 20, carbsPct: 45, fatPct: 35, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: diabetesSummary, recommend: diabetesRecommend, avoid: diabetesAvoid,
      samplePlan: SamplePlans.diabetes),
    Condition(
      id: "hypertension", name: "Hypertension (DASH)", icon: "heart.text.square",
      proteinPct: 18, carbsPct: 55, fatPct: 27, sodiumMg: 1500, satFatPctMax: 6, fiberG: 30,
      summary: "The DASH eating pattern lowers blood pressure: lots of vegetables, fruit, whole grains and legumes, lean protein, and very little salt.",
      recommend: [
        "Keep sodium under 1,500 mg per day",
        "Eat 4-5 servings each of vegetables and fruit daily",
        "Choose potassium-rich foods (bananas, sweet potatoes, beans)",
        "Pick whole grains and low-fat dairy",
        "Choose fish, poultry and legumes over red meat",
        "Cook with herbs and spices instead of salt",
      ],
      avoid: [
        "Canned soups, deli meats and other processed foods",
        "Salty snacks and fast food",
        "Soy sauce and salty condiments",
        "Excessive alcohol",
        "Sugary drinks",
      ],
      samplePlan: SamplePlans.dash),
    Condition(
      id: "heart_disease", name: "Heart disease", icon: "heart.fill",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 1500, satFatPctMax: 6, fiberG: 30,
      summary: heartSummary, recommend: heartRecommend, avoid: heartAvoid,
      samplePlan: SamplePlans.dash),
    Condition(
      id: "high_cholesterol", name: "High cholesterol", icon: "drop.triangle",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 6, fiberG: 30,
      summary: "Lower LDL cholesterol by cutting saturated fat, replacing it with unsaturated fats, and eating plenty of soluble fiber.",
      recommend: [
        "Eat soluble fiber daily (oats, beans, lentils, apples, barley)",
        "Use olive or canola oil instead of butter",
        "Eat fatty fish such as salmon twice a week",
        "Snack on a handful of nuts",
        "Fill half your plate with vegetables",
      ],
      avoid: [
        "Fatty red meat and processed meats",
        "Full-fat dairy and butter",
        "Trans fats (partially hydrogenated oils)",
        "Fried foods and commercial baked goods",
        "Coconut and palm oil in large amounts",
      ],
      samplePlan: SamplePlans.dash),
    Condition(
      id: "ckd", name: "Chronic kidney disease", icon: "cross.fill",
      proteinPct: 12, carbsPct: 58, fatPct: 30, sodiumMg: 2000, satFatPctMax: 10, fiberG: 25,
      summary: "Limit potassium, phosphorus, and sodium. Protein restriction depends on disease stage. Fluids may also be limited.",
      recommend: [
        "Follow your nephrologist's protein recommendations",
        "Limit potassium (avoid bananas, oranges, potatoes in large amounts)",
        "Limit phosphorus (limit dairy, nuts, whole grains)",
        "Keep sodium low and check labels",
        "Choose kidney-friendly fruits (apples, grapes, berries)",
        "Work with a renal dietitian for a personalized plan",
      ],
      avoid: [
        "Bananas, oranges, tomatoes, potatoes (high potassium)",
        "Dairy products in large amounts (high phosphorus)",
        "Nuts and seeds in large amounts",
        "Salt substitutes (often high in potassium)",
        "High-protein diets without medical guidance",
      ],
      flag: .highPotassium,
      samplePlan: SamplePlans.ckd),
    Condition(
      id: "liver", name: "Liver disease / cirrhosis", icon: "waveform.path.ecg",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2000, satFatPctMax: 10, fiberG: 28,
      summary: "Adequate protein prevents muscle wasting. Sodium must be strictly limited. Small frequent meals prevent hypoglycemia. Avoid alcohol completely.",
      recommend: [
        "Eat 1.2-1.5 g protein per kg body weight",
        "Have 4-6 small meals per day",
        "Include a late evening snack (complex carbs) to prevent overnight hypoglycemia",
        "Ensure adequate zinc intake (meat, legumes, nuts)",
        "Choose lean proteins (chicken, fish, eggs, legumes)",
        "Monitor fluid intake if edema is present",
      ],
      avoid: [
        "ALL alcohol - strictly zero",
        "Raw or undercooked shellfish (infection risk)",
        "High-sodium processed foods, canned soups, soy sauce",
        "Large amounts of red meat",
        "High-fat fried foods",
      ],
      flag: .alcohol,
      samplePlan: SamplePlans.liver),
    Condition(
      id: "celiac", name: "Celiac disease", icon: "leaf.fill",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 28,
      summary: "Strictly gluten-free. Even trace amounts cause intestinal damage. Focus on naturally gluten-free grains and whole foods.",
      recommend: [
        "Read all food labels carefully for gluten",
        "Choose naturally gluten-free grains: rice, quinoa, corn, potato",
        "Use certified gluten-free oats if desired",
        "Be aware of cross-contamination in kitchens",
        "Supplement iron, B12, folate, vitamin D if deficient",
        "Eat plenty of fruits, vegetables, and lean proteins",
      ],
      avoid: [
        "Wheat (bread, pasta, most baked goods)",
        "Barley and rye",
        "Beer and malt beverages",
        "Soy sauce (most contain wheat)",
        "Non-certified oats",
      ],
      flag: .gluten,
      samplePlan: SamplePlans.celiac),
    Condition(
      id: "weight_loss", name: "Obesity / weight loss", icon: "scalemass.fill",
      proteinPct: 30, carbsPct: 40, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: "Create a moderate caloric deficit (500-750 kcal/day). Focus on high-volume, nutrient-dense, low-calorie foods. High protein helps preserve muscle mass.",
      recommend: [
        "Aim for a 500-750 kcal deficit per day",
        "Prioritize high-protein foods for satiety",
        "Fill half your plate with non-starchy vegetables",
        "Choose high-fiber foods that keep you full",
        "Drink water before meals",
        "Eat slowly and mindfully",
      ],
      avoid: [
        "Sugary beverages (soda, juice, sports drinks)",
        "Ultra-processed snack foods",
        "Fast food high in calories",
        "Mindless snacking",
        "Late-night eating",
      ],
      samplePlan: SamplePlans.weightLoss),
    Condition(
      id: "hypothyroid", name: "Hypothyroidism", icon: "thermometer.medium",
      proteinPct: 25, carbsPct: 45, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: "Support thyroid function with iodine and selenium. Take levothyroxine away from foods that interfere with absorption.",
      recommend: [
        "Ensure adequate iodine intake (seafood, dairy, iodized salt)",
        "Include selenium-rich foods (Brazil nuts, tuna, eggs)",
        "Take thyroid medication 30-60 minutes before eating",
        "Avoid soy within 4 hours of medication",
        "Choose anti-inflammatory foods",
        "Maintain a healthy weight to support thyroid function",
      ],
      avoid: [
        "Large amounts of raw goitrogens (kale, cabbage) near medication time",
        "Soy products close to thyroid medication time",
        "Excess processed foods",
        "Gluten (if you also have Hashimoto's - check with your doctor)",
      ],
      samplePlan: SamplePlans.hypothyroid),
    Condition(
      id: "ibs", name: "IBS (low-FODMAP)", icon: "stomach",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 25,
      summary: "Follow a low-FODMAP diet to reduce fermentable sugars that trigger symptoms. Work with a dietitian to reintroduce foods systematically.",
      recommend: [
        "Follow a low-FODMAP diet for 4-8 weeks, then reintroduce foods",
        "Keep a food and symptom diary",
        "Eat slowly and chew food well",
        "Avoid very large meals",
        "Manage stress (a major IBS trigger)",
        "Soluble fiber may help (oats, bananas, carrots)",
      ],
      avoid: [
        "High-FODMAP foods: garlic, onion, wheat, beans",
        "Lactose (milk, soft cheeses) if sensitive",
        "Excess fructose (apples, pears, mango)",
        "Carbonated beverages",
        "Artificial sweeteners (sorbitol, mannitol)",
      ],
      flag: .highFodmap,
      samplePlan: SamplePlans.ibs),
    Condition(
      id: "ibd", name: "IBD (Crohn's, ulcerative colitis)", icon: "cross.case.fill",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 25,
      summary: "Eat enough protein and energy to avoid weight loss and malnutrition. In remission, a varied Mediterranean-style diet is encouraged; during a flare, soft, well-cooked, lower-fiber foods are easier to tolerate. Structured diets such as CDED, IBD-AID or SCD are options to try with your care team.",
      recommend: [
        "Eat regular, smaller meals with enough protein (lean meat, fish, eggs)",
        "In remission, eat a Mediterranean-style mix of vegetables, fruit, olive oil and fish",
        "During a flare, choose soft, well-cooked, lower-fiber foods",
        "With a stricture, avoid tough skins, seeds and raw fibrous vegetables",
        "Drink plenty of fluids, especially with diarrhea",
        "Ask your doctor to check iron, vitamin D, B12 and calcium",
      ],
      avoid: [
        "Ultra-processed foods with emulsifiers and additives",
        "Large amounts of processed and red meat",
        "Sugary drinks and sweets",
        "Raw, high-fiber foods during a flare",
        "Alcohol during a flare",
      ],
      samplePlan: SamplePlans.ibd),
    Condition(
      id: "eoe", name: "Eosinophilic esophagitis (EoE)", icon: "allergens",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 28,
      summary: "Food allergens drive inflammation in the esophagus. Many people follow an elimination diet set by their allergist or GI doctor, removing milk alone or up to six foods (milk, wheat, egg, soy, nuts and seafood), then adding foods back one at a time.",
      recommend: [
        "Follow the elimination diet your care team prescribed",
        "Read labels for milk, wheat, egg, soy, nuts, fish and shellfish",
        "Add foods back one at a time, with check-ups as your doctor advises",
        "Take small bites, chew well and eat slowly",
        "Drink water with meals",
        "Work with a dietitian so the diet stays nutritionally complete",
      ],
      avoid: [
        "The foods your plan removes (often milk, wheat, egg, soy, nuts, seafood)",
        "Hidden allergens in sauces, baked goods and processed foods",
        "Cross-contact in shared kitchens and fryers",
        "Dry, tough or large bites of meat and bread that can get stuck",
      ],
      flag: .eoeTriggers,
      samplePlan: SamplePlans.eoe),
    Condition(
      id: "bodybuilding", name: "Bodybuilding / weight training", icon: "figure.strengthtraining.traditional",
      proteinPct: 30, carbsPct: 45, fatPct: 25, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: "High protein intake (1.6-2.2 g/kg body weight) is essential. Sufficient carbohydrates fuel training. Aim for a 300-500 kcal surplus when building.",
      recommend: [
        "Consume 1.6-2.2 g protein per kg of body weight daily",
        "Eat protein within 30-60 minutes after a workout",
        "Include complex carbs for sustained energy",
        "Time carbohydrates around workouts",
        "Stay well hydrated during training",
        "Spread protein over 4-6 meals per day",
      ],
      avoid: [
        "Highly processed junk foods",
        "Alcohol (impairs muscle protein synthesis)",
        "Training on an empty stomach (reduces performance)",
      ],
      samplePlan: SamplePlans.bodybuilding),
    Condition(
      id: "endurance", name: "Endurance athlete", icon: "figure.run",
      proteinPct: 18, carbsPct: 60, fatPct: 22, sodiumMg: 2300, satFatPctMax: 10, fiberG: 30,
      summary: "Carbohydrates are the main fuel for long efforts. Match intake to training load, refuel quickly after sessions, and keep fluids and electrolytes up.",
      recommend: [
        "Eat carbohydrate-rich meals 2-4 hours before long sessions",
        "Take 30-60 g carbs per hour during efforts over 90 minutes",
        "Refuel with carbs and protein within an hour after training",
        "Drink to thirst and replace sodium on long or hot sessions",
        "Eat iron-rich foods (lean meat, lentils, leafy greens)",
      ],
      avoid: [
        "Trying new foods on race day",
        "Very high-fiber or high-fat meals right before training",
        "Alcohol close to hard sessions",
        "Chronic under-eating relative to training load",
      ],
      samplePlan: SamplePlans.endurance),
    Condition(
      id: "pregnancy", name: "Pregnancy", icon: "figure.and.child.holdinghands",
      proteinPct: 20, carbsPct: 50, fatPct: 30, sodiumMg: 2300, satFatPctMax: 10, fiberG: 28,
      summary: "Eat nutrient-dense foods for you and your baby, with enough folate, iron, calcium and protein, and avoid foods that carry infection or mercury risk.",
      recommend: [
        "Eat folate-rich foods (leafy greens, lentils, fortified grains)",
        "Choose iron sources (lean meat, beans) with vitamin C",
        "Have 2-3 servings of pasteurized dairy or calcium-rich alternatives",
        "Eat low-mercury fish such as salmon 2-3 times a week, fully cooked",
        "Cook meat and eggs thoroughly",
        "Limit caffeine to about 200 mg a day",
      ],
      avoid: [
        "Raw or undercooked fish, meat and eggs (sushi, sashimi)",
        "Unpasteurized milk and soft cheeses",
        "Deli meats unless heated until steaming",
        "High-mercury fish (swordfish, shark, king mackerel, tilefish)",
        "Alcohol",
      ],
      flag: .pregnancyAvoid,
      samplePlan: SamplePlans.pregnancy),
  ]
}
