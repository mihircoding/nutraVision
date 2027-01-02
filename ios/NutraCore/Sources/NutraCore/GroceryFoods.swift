/// The aisle and the usual size of each ingredient. Sizes are typical ones in the US, as the part that gets eaten: a
/// can's are its drained contents. Brands and produce vary, so the list also says how much the recipes use.
enum GroceryShelf {
    static func place(_ food: RecipeFood) -> (Aisle, ShopSize) { shelf[food.fdcId] ?? (.other, .weight) }

    static func lists(_ food: RecipeFood) -> Bool { shelf[food.fdcId] != nil }

    private static let shelf: [Int: (Aisle, ShopSize)] = {
        var out: [Int: (Aisle, ShopSize)] = [:]
        for (aisle, foods) in all {
            for (food, size) in foods { out[food.fdcId] = (aisle, size) }
        }
        return out
    }()

    /// "jar" becomes "jars".
    private static func each(_ grams: Double, _ name: String, _ names: String? = nil) -> ShopSize {
        .each(grams, name, names ?? name + "s")
    }

    private static let all: [(Aisle, [(RecipeFood, ShopSize)])] = [
        (.produce, produce), (.meatAndFish, meatAndFish), (.dairyAndEggs, dairyAndEggs), (.grains, grains),
        (.cansAndBeans, cansAndBeans), (.nutsAndSeeds, nutsAndSeeds), (.oilsAndSpices, oilsAndSpices),
    ]

    private static let produce: [(RecipeFood, ShopSize)] = [
        (.potato, each(170, "medium", "medium")), (.sweetPotato, each(130, "medium", "medium")),
        (.butternut, each(700, "squash", "squash")), (.spaghettiSquash, each(900, "squash", "squash")),
        (.zucchini, each(196, "medium", "medium")),
        (.carrot, each(61, "medium", "medium")), (.cucumber, each(300, "cucumber")),
        (.redPepper, each(119, "pepper")), (.greenPepper, each(119, "pepper")),
        (.spinach, each(142, "5-oz bag")), (.romaine, each(300, "head")), (.arugula, each(142, "5-oz bag")),
        (.kale, each(130, "bunch", "bunches")), (.cabbage, each(700, "small head")), (.redCabbage, each(700, "small head")),
        (.cauliflower, each(575, "head")),
        (.broccoli, each(300, "head")), (.greenBeans, .weight), (.eggplant, each(450, "eggplant")),
        (.bokChoy, each(400, "head")), (.tomato, each(123, "medium", "medium")), (.onion, each(110, "medium", "medium")),
        (.scallionTops, each(40, "bunch", "bunches")), (.chives, each(20, "bunch", "bunches")),
        (.garlic, each(30, "head")), (.mushrooms, each(227, "8-oz pack")), (.celery, each(450, "bunch", "bunches")),
        (.ginger, each(60, "small piece")), (.avocado, each(150, "avocado")), (.parsley, each(50, "bunch", "bunches")),
        (.basil, each(25, "bunch", "bunches")), (.cilantro, each(50, "bunch", "bunches")),
        (.mint, each(25, "bunch", "bunches")), (.dill, each(20, "bunch", "bunches")),
        (.blueberries, each(300, "pint")), (.strawberries, each(400, "1-lb box", "1-lb boxes")),
        (.raspberries, each(170, "6-oz box", "6-oz boxes")), (.cranberries, each(340, "12-oz bag")),
        (.apple, each(182, "medium", "medium")),
        (.peeledApple, each(150, "medium", "medium")), (.banana, each(118, "medium", "medium")),
        (.orange, each(131, "medium", "medium")), (.pineapple, each(900, "pineapple")),
        (.lemonJuice, each(45, "lemon")), (.limeJuice, each(30, "lime")),
    ]
    private static let meatAndFish: [(RecipeFood, ShopSize)] = [
        (.chickenBreast, .weight), (.chickenThigh, .weight), (.groundTurkey, .weight), (.sirloin, .weight),
        (.porkTenderloin, .weight), (.salmon, .weight), (.cod, .weight), (.tilapia, .weight), (.shrimp, .weight),
    ]
    private static let dairyAndEggs: [(RecipeFood, ShopSize)] = [
        (.egg, each(50, "large", "large")), (.eggWhite, each(33, "egg, white only", "eggs, whites only")),
        (.milk, each(976, "quart")), (.greekYogurt, each(907, "32-oz tub")), (.cottageCheese, each(454, "16-oz tub")),
        (.feta, each(170, "6-oz pack")), (.tofu, each(396, "14-oz block")), (.almondMilk, each(946, "quart")),
        (.edamame, each(340, "12-oz bag")),
    ]
    private static let grains: [(RecipeFood, ShopSize)] = [
        (.oats, each(510, "18-oz pack")), (.brownRice, each(907, "2-lb bag")), (.whiteRice, each(907, "2-lb bag")),
        (.quinoa, each(454, "1-lb bag")), (.millet, each(454, "1-lb bag")), (.cornmeal, each(680, "24-oz bag")),
        (.barley, each(454, "1-lb bag")), (.bulgur, each(454, "1-lb bag")), (.wholeWheatPasta, each(454, "1-lb box", "1-lb boxes")),
        (.whitePasta, each(454, "1-lb box", "1-lb boxes")), (.tapioca, each(227, "8-oz box", "8-oz boxes")),
        (.riceNoodles, each(227, "8-oz pack")), (.wholeWheatBread, each(600, "loaf", "loaves")),
        (.whiteBread, each(600, "loaf", "loaves")), (.whitePita, each(360, "pack of 6", "packs of 6")),
        (.wholeWheatPita, each(384, "pack of 6", "packs of 6")), (.cornTortillas, each(720, "pack of 30", "packs of 30")),
        (.popcorn, each(150, "bag")),
    ]
    private static let cansAndBeans: [(RecipeFood, ShopSize)] = [
        (.cannedTomatoes, each(411, "14.5-oz can")), (.cannedSalmon, each(142, "5-oz can")), (.cannedTuna, each(113, "5-oz can")),
        (.chickpeas, each(255, "15-oz can")), (.blackBeans, each(255, "15-oz can")), (.whiteBeans, each(255, "15-oz can")),
        (.lentils, each(454, "1-lb bag")), (.redLentils, each(454, "1-lb bag")), (.peaches, each(250, "15-oz can")),
        (.pears, each(250, "15-oz can")),
        (.applesauce, each(680, "24-oz jar")),
    ]
    private static let nutsAndSeeds: [(RecipeFood, ShopSize)] = [
        (.chia, each(340, "12-oz bag")), (.flax, each(400, "14-oz bag")), (.pumpkinSeeds, each(227, "8-oz bag")),
        (.sesameSeeds, each(60, "small jar")), (.tahini, each(454, "16-oz jar")), (.almonds, each(227, "8-oz bag")),
        (.walnuts, each(227, "8-oz bag")), (.pecans, each(227, "8-oz bag")), (.macadamias, each(142, "5-oz bag")),
        (.peanutButter, each(454, "16-oz jar")), (.dates, each(227, "8-oz pack")),
    ]
    private static let oilsAndSpices: [(RecipeFood, ShopSize)] = [
        (.oliveOil, each(460, "bottle")), (.canolaOil, each(460, "bottle")), (.sesameOil, each(150, "small bottle")),
        (.mayonnaise, each(420, "jar")),
        (.mapleSyrup, each(330, "bottle")), (.honey, each(340, "jar")), (.ciderVinegar, each(470, "bottle")),
        (.tamari, each(296, "bottle")), (.mustard, each(226, "bottle")), (.salt, each(737, "pack")),
        (.cornstarch, each(454, "box", "boxes")), (.riceFlour, each(680, "24-oz bag")), (.bakingPowder, each(230, "can")),
        (.cocoa, each(227, "8-oz can")), (.cinnamon, each(60, "jar")), (.cumin, each(50, "jar")), (.paprika, each(50, "jar")),
        (.turmeric, each(50, "jar")), (.blackPepper, each(50, "jar")), (.oregano, each(20, "jar")), (.thyme, each(20, "jar")),
        (.curryPowder, each(50, "jar")),
    ]
}
