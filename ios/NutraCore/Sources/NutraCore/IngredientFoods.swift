import Foundation

/// A common ingredient: what a cup or a piece of it weighs, and which of the app's own USDA foods it is.
struct IngredientFood: Sendable {
    let names: [String]
    /// Only when a recipe that says no more than the name means this very food. A can of beans has salt in it that the
    /// app's "no salt added" beans don't, so beans are looked up instead.
    let food: RecipeFood?
    /// The food is the usual kind of several, such as white rice for "rice".
    let isUsualKind: Bool
    /// What to search for when that finds more than the name does.
    let search: String?
    let cup: Double?
    /// A medium one.
    let each: Double?
    /// Grams in a "clove", "can" and so on.
    let pieces: [String: Double]
    let aisle: Aisle?
}

/// Typical weights, rounded from USDA's household measures. Cooks and brands differ, so the app calls them estimates.
enum IngredientFoods {
    static let water: Set<String> = ["water", "ice", "ice cube", "ice water", "boiling water", "hot water", "tap water", "warm water", "cold water",
                                     "filtered water", "cooking water", "pasta water"]

    static func isWater(_ name: String) -> Bool { water.contains(IngredientName.key(name)) }

    /// By its whole name: "garlic powder" is not garlic.
    static func exact(_ name: String) -> IngredientFood? {
        byName[IngredientName.key(name, keepingAll: true)] ?? byName[IngredientName.key(name)]
    }

    /// By the end of its name, for a weight only: "sharp cheddar cheese" weighs what cheddar cheese does.
    static func similar(_ name: String) -> IngredientFood? {
        var words = IngredientName.key(name).split(separator: " ")[...]
        while words.count > 1 {
            words = words.dropFirst()
            if let found = byName[words.joined(separator: " ")] { return found }
        }
        return nil
    }

    static let all: [IngredientFood] = produce + animal + pantry + baking + seasonings

    private static let byName: [String: IngredientFood] = {
        var out: [String: IngredientFood] = [:]
        for food in all {
            for name in food.names {
                out[IngredientName.key(name, keepingAll: true)] = food
            }
        }
        for food in all {
            for name in food.names where out[IngredientName.key(name)] == nil { out[IngredientName.key(name)] = food }
        }
        return out
    }()

    private static func f(_ names: String, _ food: RecipeFood? = nil, usual: Bool = false, search: String? = nil, cup: Double? = nil,
                          each: Double? = nil, _ pieces: [String: Double] = [:], _ aisle: Aisle? = nil) -> IngredientFood {
        IngredientFood(names: names.components(separatedBy: ", "), food: food, isUsualKind: usual, search: search, cup: cup, each: each,
                       pieces: pieces, aisle: aisle)
    }

    private static let produce: [IngredientFood] = [
        f("onion, yellow onion, white onion, red onion, brown onion, sweet onion", .onion, cup: 160, each: 110, ["slice": 14]),
        f("garlic, garlic clove, clove garlic, clove of garlic", .garlic, cup: 136, each: 3, ["clove": 3, "head": 30]),
        f("shallot", search: "shallots raw", cup: 160, each: 30, [:], .produce),
        f("green onion, scallion, spring onion", search: "onions spring or scallions raw", cup: 100, each: 15, ["bunch": 100, "stalk": 15], .produce),
        f("leek", search: "leeks raw", cup: 89, each: 89, [:], .produce),
        f("chive, fresh chives", .chives, cup: 48, ["bunch": 20]),
        f("carrot", .carrot, cup: 128, each: 61),
        f("celery, celery stalk, celery rib, stalk celery, rib celery", .celery, cup: 101, each: 40, ["stalk": 40, "bunch": 450]),
        f("potato, white potato, russet potato, yukon gold potato, red potato, gold potato", .potato, usual: true, cup: 150, each: 170),
        f("sweet potato", .sweetPotato, cup: 133, each: 130),
        f("butternut squash", .butternut, cup: 140, each: 700),
        f("spaghetti squash", .spaghettiSquash, cup: 101, each: 900),
        f("zucchini, courgette", .zucchini, cup: 124, each: 196),
        f("cucumber, english cucumber", .cucumber, cup: 104, each: 300),
        f("red bell pepper, red pepper", .redPepper, cup: 149, each: 119),
        f("green bell pepper, green pepper", .greenPepper, cup: 149, each: 119),
        f("bell pepper", .redPepper, usual: true, cup: 149, each: 119),
        f("jalapeno, jalapeno pepper", search: "peppers jalapeno raw", cup: 90, each: 14, [:], .produce),
        f("spinach, baby spinach, spinach leaves", .spinach, cup: 30, ["bag": 142, "bunch": 340]),
        f("romaine, romaine lettuce", .romaine, cup: 47, each: 300, ["head": 300, "leaf": 20]),
        f("arugula, rocket", .arugula, cup: 20, ["bag": 142]),
        f("kale, kale leaves", .kale, cup: 21, ["bunch": 130]),
        f("cabbage, green cabbage, white cabbage", .cabbage, cup: 89, each: 900, ["head": 900]),
        f("red cabbage, purple cabbage", .redCabbage, cup: 89, each: 840, ["head": 840]),
        f("cauliflower, cauliflower floret", .cauliflower, cup: 107, ["head": 575]),
        f("broccoli, broccoli floret", .broccoli, cup: 91, ["head": 300]),
        f("green bean, string bean", .greenBeans, cup: 100),
        f("eggplant, aubergine", .eggplant, cup: 82, each: 450),
        f("bok choy, pak choi", .bokChoy, cup: 70, each: 400, ["head": 400]),
        f("tomato, roma tomato, plum tomato", .tomato, cup: 180, each: 123, ["slice": 20]),
        f("cherry tomato, grape tomato", .tomato, cup: 149, each: 17),
        f("mushroom, white mushroom, button mushroom", .mushrooms, cup: 70, each: 18),
        f("cremini mushroom, baby bella mushroom, portobello mushroom", search: "mushrooms brown italian or crimini raw", cup: 72, each: 20, [:], .produce),
        f("ginger, ginger root, root ginger", .ginger, cup: 96),
        f("avocado", .avocado, cup: 150, each: 150),
        f("parsley, flat-leaf parsley, italian parsley, parsley leaves", .parsley, cup: 60, ["bunch": 50, "sprig": 1]),
        f("basil, basil leaves", .basil, cup: 24, ["bunch": 25, "leaf": 0.5]),
        f("cilantro, cilantro leaves, fresh coriander, coriander leaves", .cilantro, cup: 16, ["bunch": 50, "sprig": 2.2]),
        f("mint, mint leaves", .mint, cup: 60, ["bunch": 25, "sprig": 2, "leaf": 0.1]),
        f("fresh dill", .dill, cup: 9, ["bunch": 20, "sprig": 0.2]),
        f("blueberry", .blueberries, cup: 148), f("strawberry", .strawberries, cup: 150, each: 12),
        f("raspberry", .raspberries, cup: 123), f("fresh cranberry", .cranberries, cup: 100),
        f("apple", .apple, usual: true, cup: 125, each: 182),
        f("banana", .banana, cup: 150, each: 118), f("orange", .orange, cup: 180, each: 131),
        f("pineapple, pineapple chunks", .pineapple, usual: true, cup: 165, each: 900),
        f("lemon", search: "lemons raw without peel", each: 58, [:], .produce), f("lime", search: "limes raw", each: 67, [:], .produce),
        f("lemon juice", .lemonJuice, cup: 244, each: 45), f("lime juice", .limeJuice, cup: 242, each: 30),
        f("orange juice", search: "orange juice raw", cup: 248, each: 86, [:], .produce),
        f("lemon zest, lime zest, orange zest, lemon peel", search: "lemon peel raw", cup: 96, each: 6, [:], .produce),
        f("mango", search: "mangos raw", cup: 165, each: 207, [:], .produce), f("peach", search: "peaches raw", cup: 154, each: 150, [:], .produce),
        f("corn, sweetcorn, corn kernels", search: "corn sweet yellow raw", cup: 145, ["ear": 90], .produce),
        f("pea, green pea, frozen peas", search: "peas green frozen unprepared", cup: 134, [:], .produce),
        f("asparagus", search: "asparagus raw", cup: 134, each: 16, ["bunch": 400], .produce),
        f("lettuce, iceberg lettuce", search: "lettuce iceberg raw", cup: 57, ["head": 540, "leaf": 15], .produce),
        f("date, medjool date", .dates, usual: true, cup: 147, each: 7.1),
        f("raisin", search: "raisins dark seedless", cup: 145, [:], .produce),
    ]

    private static let animal: [IngredientFood] = [
        f("chicken breast, chicken breast half", .chickenBreast, usual: true, cup: 140, each: 200),
        f("chicken, cooked chicken, rotisserie chicken", search: "chicken breast meat only cooked roasted", cup: 140, [:], .meatAndFish),
        f("chicken thigh", .chickenThigh, usual: true, cup: 140, each: 110),
        f("ground turkey", .groundTurkey, usual: true, cup: 225),
        f("ground beef, beef mince, minced beef, hamburger meat", search: "beef ground 80% lean raw", cup: 225, [:], .meatAndFish),
        f("sirloin steak, top sirloin steak", .sirloin, usual: true, each: 227),
        f("pork tenderloin", .porkTenderloin, each: 454),
        f("bacon, bacon slice, slice bacon", search: "pork cured bacon unprepared", each: 28, ["slice": 28], .meatAndFish),
        f("ham", search: "ham sliced regular", cup: 140, ["slice": 28], .meatAndFish),
        f("salmon, salmon fillet", .salmon, usual: true, each: 170, ["fillet": 170]),
        f("cod, cod fillet", .cod, each: 150, ["fillet": 150]), f("tilapia, tilapia fillet", .tilapia, each: 116, ["fillet": 116]),
        f("shrimp, prawn", search: "crustaceans shrimp raw", each: 12, [:], .meatAndFish),
        f("egg", .egg, cup: 243, each: 50), f("egg white", .eggWhite, cup: 243, each: 33),
        f("egg yolk", search: "egg yolk raw fresh", cup: 243, each: 17, [:], .dairyAndEggs),
        f("milk, whole milk", search: "milk whole 3.25% milkfat", cup: 244, [:], .dairyAndEggs),
        f("2% milk, reduced-fat milk", search: "milk reduced fat fluid 2% milkfat", cup: 244, [:], .dairyAndEggs),
        f("1% milk, low-fat milk, lowfat milk", .milk, cup: 244),
        f("skim milk, nonfat milk, fat-free milk", search: "milk nonfat fluid", cup: 245, [:], .dairyAndEggs),
        f("buttermilk", search: "milk buttermilk fluid cultured lowfat", cup: 245, [:], .dairyAndEggs),
        f("unsweetened almond milk", .almondMilk, cup: 262),
        f("almond milk, soy milk, oat milk", cup: 245, [:], .dairyAndEggs),
        f("heavy cream, heavy whipping cream, whipping cream, double cream", search: "cream fluid heavy whipping", cup: 238, [:], .dairyAndEggs),
        f("half-and-half, half and half", search: "cream fluid half and half", cup: 242, [:], .dairyAndEggs),
        f("sour cream", search: "cream sour cultured", cup: 230, [:], .dairyAndEggs),
        f("cream cheese", search: "cheese cream", cup: 232, ["package": 227, "block": 227], .dairyAndEggs),
        f("nonfat greek yogurt, fat-free greek yogurt, plain nonfat greek yogurt", .greekYogurt, cup: 245),
        f("yogurt, greek yogurt, natural yogurt", cup: 245, [:], .dairyAndEggs),
        f("cottage cheese", search: "cheese cottage lowfat 2% milkfat", cup: 226, [:], .dairyAndEggs),
        f("ricotta, ricotta cheese", search: "cheese ricotta whole milk", cup: 246, [:], .dairyAndEggs),
        f("feta, feta cheese, crumbled feta", .feta, cup: 150),
        f("cheddar, cheddar cheese, sharp cheddar cheese", search: "cheese cheddar", cup: 113, ["slice": 28], .dairyAndEggs),
        f("mozzarella, mozzarella cheese", search: "cheese mozzarella whole milk", cup: 112, ["slice": 28], .dairyAndEggs),
        f("parmesan, parmesan cheese, grated parmesan cheese", search: "cheese parmesan grated", cup: 100, [:], .dairyAndEggs),
        f("cheese", cup: 113, ["slice": 28], .dairyAndEggs),
        f("extra-firm tofu", .tofu, cup: 252, each: 396, ["block": 396, "package": 396]),
        f("tofu, firm tofu", search: "tofu raw firm", cup: 252, each: 396, ["block": 396, "package": 396], .dairyAndEggs),
        f("butter, salted butter", search: "butter salted", cup: 227, ["stick": 113], .dairyAndEggs),
        f("unsalted butter", search: "butter without salt", cup: 227, ["stick": 113], .dairyAndEggs),
        f("margarine", search: "margarine regular", cup: 227, ["stick": 113], .dairyAndEggs),
    ]

    private static let pantry: [IngredientFood] = [
        f("oats, rolled oats, old-fashioned oats, old-fashioned rolled oats, quick oats, oatmeal", .oats, cup: 81),
        f("white rice, long-grain white rice, long-grain rice", .whiteRice, cup: 185), f("rice, basmati rice, jasmine rice", .whiteRice, usual: true, cup: 185),
        f("brown rice, long-grain brown rice", .brownRice, cup: 185),
        f("cooked rice, cooked white rice", search: "rice white long-grain regular cooked", cup: 158, [:], .grains),
        f("cooked brown rice", search: "rice brown long-grain cooked", cup: 195, [:], .grains),
        f("quinoa, dry quinoa", .quinoa, cup: 170), f("cooked quinoa", search: "quinoa cooked", cup: 185, [:], .grains),
        f("millet", .millet, cup: 200), f("cornmeal, yellow cornmeal", .cornmeal, cup: 157), f("pearl barley, barley", .barley, cup: 200),
        f("bulgur, bulgur wheat", .bulgur, cup: 140), f("couscous", search: "couscous dry", cup: 173, [:], .grains),
        f("whole-wheat pasta, whole wheat spaghetti, whole wheat penne", .wholeWheatPasta, cup: 100),
        f("pasta, dry pasta, dried pasta, dried spaghetti, spaghetti, penne, penne pasta, macaroni, elbow macaroni, fusilli, rigatoni, linguine, fettuccine", .whitePasta, usual: true, cup: 105,
          ["box": 454, "package": 454]),
        f("rice noodles", .riceNoodles),
        f("whole-wheat bread", .wholeWheatBread, ["slice": 32]), f("white bread, sandwich bread", .whiteBread, ["slice": 29]),
        f("bread", search: "bread white commercially prepared", ["slice": 29], .grains),
        f("corn tortilla", .cornTortillas, each: 24), f("flour tortilla", search: "tortillas ready-to-bake or -fry flour", each: 49, [:], .grains),
        f("breadcrumbs, bread crumbs, dry breadcrumbs", search: "bread crumbs dry grated plain", cup: 108, [:], .grains),
        f("panko, panko breadcrumbs", search: "bread crumbs panko", cup: 50, [:], .grains),
        // Drained, since that is what goes in; a can holds about 60% beans.
        f("black beans, canned black beans", search: "beans black canned low sodium", cup: 172, ["can": 425], .cansAndBeans),
        f("chickpeas, garbanzo beans, canned chickpeas, canned garbanzo beans", search: "chickpeas canned drained solids", cup: 164, ["can": 425], .cansAndBeans),
        f("kidney beans, red kidney beans, canned kidney beans", search: "beans kidney red canned drained solids", cup: 177, ["can": 425], .cansAndBeans),
        f("white beans, cannellini beans, great northern beans, navy beans", search: "beans white canned", cup: 177, ["can": 425], .cansAndBeans),
        f("pinto beans", search: "beans pinto canned drained solids", cup: 171, ["can": 425], .cansAndBeans),
        f("dry lentils, green lentils, brown lentils", .lentils, cup: 192), f("lentils", .lentils, usual: true, cup: 192),
        f("red lentils", .redLentils, cup: 192),
        f("canned tomatoes, crushed tomatoes, canned diced tomatoes, canned crushed tomatoes, whole peeled tomatoes, stewed tomatoes",
          search: "tomatoes red ripe canned packed in tomato juice", cup: 240, ["can": 411], .cansAndBeans),
        f("tomato sauce", search: "tomato products canned sauce", cup: 245, ["can": 425], .cansAndBeans),
        f("tomato paste", search: "tomato products canned paste", cup: 262, ["can": 170], .cansAndBeans),
        f("sun-dried tomato", search: "tomatoes sun-dried", cup: 54, each: 2, [:], .cansAndBeans),
        f("coconut milk", search: "nuts coconut milk canned", cup: 226, ["can": 400], .cansAndBeans),
        f("tuna, canned tuna", search: "fish tuna light canned in water drained solids", cup: 154, ["can": 113], .cansAndBeans),
        f("chicken broth, chicken stock", search: "soup chicken broth ready-to-serve", cup: 240, [:], .cansAndBeans),
        f("vegetable broth, vegetable stock", search: "soup vegetable broth ready to serve", cup: 240, [:], .cansAndBeans),
        f("beef broth, beef stock", search: "soup beef broth ready-to-serve", cup: 240, [:], .cansAndBeans),
        f("salsa", search: "sauce salsa ready-to-serve", cup: 259, [:], .cansAndBeans),
        f("unsweetened applesauce", .applesauce, cup: 244),
        f("almond", .almonds, cup: 143, each: 1.2), f("walnut, walnut halves", .walnuts, cup: 110), f("pecan, pecan halves", .pecans, cup: 105),
        f("cashew", search: "nuts cashew nuts raw", cup: 137, [:], .nutsAndSeeds), f("peanut", search: "peanuts all types raw", cup: 146, [:], .nutsAndSeeds),
        f("pine nut", search: "nuts pine nuts dried", cup: 135, [:], .nutsAndSeeds),
        f("chia seeds", .chia, cup: 192), f("ground flaxseed, flaxseed meal, ground flax", .flax, cup: 112),
        f("pumpkin seeds, pepitas", .pumpkinSeeds, cup: 129), f("sesame seeds", .sesameSeeds, cup: 144), f("tahini", .tahini, cup: 240),
        f("unsalted peanut butter", .peanutButter, cup: 258),
        f("peanut butter, creamy peanut butter", search: "peanut butter smooth style with salt", cup: 258, [:], .nutsAndSeeds),
        f("shredded coconut, coconut flakes", search: "nuts coconut meat dried sweetened shredded", cup: 93, [:], .nutsAndSeeds),
    ]

    private static let baking: [IngredientFood] = [
        f("flour, all-purpose flour, all purpose flour, ap flour, white flour, unbleached all-purpose flour",
          search: "wheat flour white all-purpose enriched", cup: 125, [:], .oilsAndSpices),
        f("bread flour", search: "wheat flour white bread enriched", cup: 137, [:], .oilsAndSpices),
        f("self-rising flour", search: "wheat flour white all-purpose self-rising enriched", cup: 125, [:], .oilsAndSpices),
        f("whole-wheat flour", search: "wheat flour whole-grain", cup: 120, [:], .oilsAndSpices),
        f("almond flour, almond meal", search: "flour almond", cup: 96, [:], .oilsAndSpices),
        f("rice flour, white rice flour", .riceFlour, cup: 158), f("cornstarch, corn starch, cornflour", .cornstarch, cup: 128),
        f("sugar, white sugar, granulated sugar, caster sugar", search: "sugars granulated", cup: 200, [:], .oilsAndSpices),
        f("brown sugar, light brown sugar, dark brown sugar", search: "sugars brown", cup: 213, [:], .oilsAndSpices),
        f("powdered sugar, confectioners' sugar, confectioners sugar, icing sugar", search: "sugars powdered", cup: 120, [:], .oilsAndSpices),
        f("honey", .honey, cup: 339), f("maple syrup, pure maple syrup", .mapleSyrup, cup: 322),
        f("molasses", search: "molasses", cup: 337, [:], .oilsAndSpices),
        f("baking powder", .bakingPowder, cup: 221), f("baking soda, bicarbonate of soda", search: "leavening agents baking soda", cup: 221, [:], .oilsAndSpices),
        f("yeast, active dry yeast, instant yeast, dry yeast, dried yeast", search: "leavening agents yeast baker's active dry", cup: 192, ["envelope": 7, "package": 7], .oilsAndSpices),
        f("unsweetened cocoa powder, cocoa powder, unsweetened cocoa", .cocoa, cup: 86),
        f("chocolate chips, semisweet chocolate chips, semi-sweet chocolate chips, dark chocolate chips", search: "candies semisweet chocolate", cup: 168, [:], .oilsAndSpices),
        f("vanilla, vanilla extract, pure vanilla extract", search: "vanilla extract", cup: 208, [:], .oilsAndSpices),
        f("olive oil, extra virgin olive oil, extra-virgin olive oil, virgin olive oil", .oliveOil, cup: 216),
        f("canola oil, rapeseed oil", .canolaOil, cup: 218), f("sesame oil, toasted sesame oil", .sesameOil, cup: 218),
        f("vegetable oil, oil, cooking oil, neutral oil", search: "oil soybean salad or cooking", cup: 218, [:], .oilsAndSpices),
        f("coconut oil", search: "oil coconut", cup: 218, [:], .oilsAndSpices), f("avocado oil", search: "oil avocado", cup: 218, [:], .oilsAndSpices),
    ]

    private static let seasonings: [IngredientFood] = [
        f("salt, table salt, fine salt", .salt, cup: 292), f("sea salt, fine sea salt", .salt, usual: true, cup: 270),
        f("kosher salt, coarse salt, flaky salt, coarse sea salt", .salt, usual: true, cup: 230),
        f("black pepper, ground black pepper, pepper, cracked black pepper", .blackPepper, cup: 110),
        f("cinnamon, ground cinnamon", .cinnamon, cup: 125), f("cumin, ground cumin", .cumin, cup: 100),
        f("paprika, sweet paprika, smoked paprika", .paprika, cup: 110), f("turmeric, ground turmeric", .turmeric, cup: 145),
        f("oregano, dried oregano", .oregano, cup: 48), f("dried thyme", .thyme, cup: 48),
        f("thyme, fresh thyme, thyme leaves", search: "thyme fresh", cup: 38, ["sprig": 0.8], .produce),
        f("rosemary, fresh rosemary", search: "rosemary fresh", cup: 27, ["sprig": 2], .produce),
        f("curry powder", search: "spices curry powder", cup: 101, [:], .oilsAndSpices),
        f("chili powder, chilli powder", search: "spices chili powder", cup: 128, [:], .oilsAndSpices),
        f("garlic powder", search: "spices garlic powder", cup: 155, [:], .oilsAndSpices),
        f("onion powder", search: "spices onion powder", cup: 115, [:], .oilsAndSpices),
        f("red pepper flakes, crushed red pepper, crushed red pepper flakes, chili flakes, cayenne, cayenne pepper", search: "spices pepper red or cayenne",
          cup: 85, [:], .oilsAndSpices),
        f("ground ginger", search: "spices ginger ground", cup: 86, [:], .oilsAndSpices), f("nutmeg, ground nutmeg", search: "spices nutmeg ground", cup: 112, [:], .oilsAndSpices),
        f("ground cloves", search: "spices cloves ground", cup: 104, [:], .oilsAndSpices),
        f("dried basil", search: "spices basil dried", cup: 34, [:], .oilsAndSpices), f("dried parsley", search: "spices parsley dried", cup: 24, [:], .oilsAndSpices),
        f("italian seasoning, dried italian herbs", cup: 48, [:], .oilsAndSpices),
        f("bay leaf", search: "spices bay leaf", each: 0.6, ["leaf": 0.6], .oilsAndSpices),
        f("soy sauce", search: "soy sauce made from soy and wheat shoyu", cup: 255, [:], .oilsAndSpices),
        f("low-sodium soy sauce, reduced-sodium soy sauce", search: "soy sauce reduced sodium", cup: 255, [:], .oilsAndSpices),
        f("tamari", .tamari, cup: 288), f("fish sauce", search: "sauce fish ready-to-serve", cup: 288, [:], .oilsAndSpices),
        f("worcestershire sauce", search: "sauce worcestershire", cup: 275, [:], .oilsAndSpices),
        f("hot sauce", search: "sauce ready-to-serve pepper or hot", cup: 227, [:], .oilsAndSpices),
        f("yellow mustard, mustard", .mustard, usual: true, cup: 249), f("dijon mustard", search: "mustard dijon", cup: 249, [:], .oilsAndSpices),
        f("ketchup", search: "catsup", cup: 240, [:], .oilsAndSpices),
        f("mayonnaise, mayo", search: "salad dressing mayonnaise regular", cup: 220, [:], .oilsAndSpices),
        f("apple cider vinegar, cider vinegar", .ciderVinegar, cup: 239),
        f("vinegar, white vinegar, distilled white vinegar", search: "vinegar distilled", cup: 238, [:], .oilsAndSpices),
        f("red wine vinegar, white wine vinegar, rice vinegar", search: "vinegar red wine", cup: 239, [:], .oilsAndSpices),
        f("balsamic vinegar", search: "vinegar balsamic", cup: 255, [:], .oilsAndSpices),
        f("white wine, dry white wine", search: "alcoholic beverage wine table white", cup: 235, [:], .other),
        f("red wine, dry red wine", search: "alcoholic beverage wine table red", cup: 235, [:], .other),
    ]
}
