import Foundation

// Nutrients per 100 g from USDA FoodData Central, SR Legacy (April 2018 data, public domain). The comment over each
// food is the USDA entry; `fdc` is its id: https://fdc.nal.usda.gov/food-details/<id>/nutrients
// Every row was checked in January 2027 against USDA's own SR Legacy CSV download.
// USDA lists no sugar for these, so they count as 0 g:
// quinoa, millet, mint, dill, cannedSalmon, shrimp, redLentils, whiteBeans, chia, tahini, popcorn, mayonnaise.
// The low-FODMAP amounts are from general knowledge of the Monash University lists, not copied from them.

/// kcal, protein, carbs, fat, saturated fat, sodium, fiber, sugar, potassium, phosphorus.
private func n(_ kcal: Double, _ protein: Double, _ carbs: Double, _ fat: Double, _ sat: Double, _ sodium: Double,
               _ fiber: Double, _ sugar: Double, _ potassium: Double, _ phosphorus: Double) -> Nutrients {
  Nutrients(kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat, satFatG: sat, sodiumMg: sodium,
            fiberG: fiber, sugarG: sugar, potassiumMg: potassium, phosphorusMg: phosphorus)
}

// MARK: Grains

extension RecipeFood {
  /// Cereals, oats, regular and quick, not fortified, dry
  static let oats = RecipeFood(
    "Rolled oats, certified gluten-free", fdc: 173904,
    n(379, 13.15, 67.7, 6.52, 1.11, 6, 10.1, 0.99, 362, 410), fodmapMaxG: 52, gentle: false)
  /// Rice, brown, long-grain, raw
  static let brownRice = RecipeFood(
    "Brown rice, dry", fdc: 169703,
    n(367, 7.54, 76.25, 3.2, 0.591, 5, 3.6, 0.66, 250, 311), gentle: false)
  /// Rice, white, long-grain, regular, raw, enriched
  static let whiteRice = RecipeFood(
    "White rice, dry", fdc: 168877,
    n(365, 7.13, 79.95, 0.66, 0.18, 5, 1.3, 0.12, 115, 115))
  /// Quinoa, uncooked
  static let quinoa = RecipeFood(
    "Quinoa, dry, rinsed", fdc: 168874,
    n(368, 14.12, 64.16, 6.07, 0.706, 5, 7, 0, 563, 457), gentle: false)
  /// Millet, raw
  static let millet = RecipeFood(
    "Millet, dry", fdc: 169702,
    n(378, 11.02, 72.85, 4.22, 0.723, 5, 8.5, 0, 195, 285), gentle: false)
  /// Cornmeal, degermed, enriched, white
  static let cornmeal = RecipeFood(
    "Fine cornmeal", fdc: 168922,
    n(370, 7.11, 79.45, 1.75, 0.22, 7, 3.9, 1.61, 142, 99))
  /// Barley, pearled, raw
  static let barley = RecipeFood(
    "Pearl barley, dry", fdc: 170284,
    n(352, 9.91, 77.72, 1.16, 0.244, 9, 15.6, 0.8, 280, 221), gluten: true, fodmapMaxG: 0, gentle: false)
  /// Bulgur, dry
  static let bulgur = RecipeFood(
    "Bulgur wheat, dry", fdc: 170688,
    n(342, 12.29, 75.87, 1.33, 0.232, 17, 12.5, 0.41, 410, 300), contains: [.wheat], gluten: true, fodmapMaxG: 0, gentle: false)
  /// Pasta, whole-wheat, dry
  static let wholeWheatPasta = RecipeFood(
    "Whole-wheat pasta, dry", fdc: 169738,
    n(352, 13.87, 73.37, 2.93, 0.428, 6, 9.2, 2.74, 434, 343), contains: [.wheat], gluten: true, fodmapMaxG: 0, gentle: false)
  /// Pasta, dry, enriched
  static let whitePasta = RecipeFood(
    "White pasta, dry", fdc: 169736,
    n(371, 13.04, 74.67, 1.51, 0.277, 6, 3.2, 2.67, 223, 189), contains: [.wheat], gluten: true, fodmapMaxG: 0)
  /// Rice noodles, dry
  static let riceNoodles = RecipeFood(
    "Rice noodles (gluten-free), dry", fdc: 169742,
    n(364, 5.95, 80.18, 0.56, 0.153, 182, 1.6, 0.12, 30, 153))
  /// Bread, whole-wheat, commercially prepared
  static let wholeWheatBread = RecipeFood(
    "Whole-wheat bread", fdc: 172688,
    n(252, 12.45, 42.71, 3.5, 0.722, 455, 6, 4.34, 254, 212), contains: [.wheat], gluten: true, fodmapMaxG: 0, gentle: false)
  /// Bread, white, commercially prepared
  static let whiteBread = RecipeFood(
    "White bread", fdc: 174924,
    n(266, 8.85, 49.42, 3.33, 0.698, 490, 2.7, 5.67, 126, 98), contains: [.wheat], gluten: true, fodmapMaxG: 0)
  /// Bread, pita, whole-wheat
  static let wholeWheatPita = RecipeFood(
    "Whole-wheat pita", fdc: 174916,
    n(262, 9.8, 55.89, 1.71, 0.208, 421, 6.1, 2.87, 170, 180), contains: [.wheat], gluten: true, fodmapMaxG: 0, gentle: false)
  /// Bread, pita, white, enriched
  static let whitePita = RecipeFood(
    "White pita", fdc: 174915,
    n(275, 9.1, 55.7, 1.2, 0.166, 536, 2.2, 1.3, 120, 97), contains: [.wheat], gluten: true, fodmapMaxG: 0)
  /// Tortillas, ready-to-bake or -fry, corn
  static let cornTortillas = RecipeFood(
    "Corn tortillas (gluten-free)", fdc: 175036,
    n(218, 5.7, 44.64, 2.85, 0.453, 45, 6.3, 0.88, 186, 314), fodmapMaxG: 50, gentle: false)
  /// Rice flour, white, unenriched
  static let riceFlour = RecipeFood(
    "White rice flour (gluten-free)", fdc: 169714,
    n(366, 5.95, 80.13, 1.42, 0.386, 0, 2.4, 0.12, 76, 98))
  /// Cornstarch
  static let cornstarch = RecipeFood(
    "Cornstarch", fdc: 169698,
    n(381, 0.26, 91.27, 0.05, 0.009, 9, 0.9, 0, 3, 13))
  /// Tapioca, pearl, dry
  static let tapioca = RecipeFood(
    "Small tapioca pearls, dry", fdc: 169717,
    n(358, 0.19, 88.69, 0.02, 0.005, 1, 0.9, 3.35, 11, 7))
}

// MARK: Vegetables

extension RecipeFood {
  /// Potatoes, white, flesh and skin, raw
  static let potato = RecipeFood(
    "White potatoes", fdc: 170028,
    n(69, 1.68, 15.71, 0.1, 0.026, 16, 2.4, 1.15, 407, 62))
  /// Sweet potato, raw, unprepared
  static let sweetPotato = RecipeFood(
    "Sweet potatoes, peeled", fdc: 168482,
    n(86, 1.57, 20.12, 0.05, 0.018, 55, 3, 4.18, 337, 47), fodmapMaxG: 75)
  /// Squash, winter, butternut, raw
  static let butternut = RecipeFood(
    "Butternut squash, peeled", fdc: 169295,
    n(45, 1, 11.69, 0.1, 0.021, 4, 2, 2.2, 352, 33), fodmapMaxG: 45)
  /// Squash, winter, spaghetti, raw
  static let spaghettiSquash = RecipeFood(
    "Spaghetti squash, peeled and seeded", fdc: 169298,
    n(31, 0.64, 6.91, 0.57, 0.117, 17, 1.5, 2.76, 108, 12), fodmapMaxG: 75)
  /// Squash, summer, zucchini, includes skin, raw
  static let zucchini = RecipeFood(
    "Zucchini", fdc: 169291,
    n(17, 1.21, 3.11, 0.32, 0.084, 8, 1, 2.5, 261, 38), fodmapMaxG: 65)
  /// Carrots, raw
  static let carrot = RecipeFood(
    "Carrots, peeled", fdc: 170393,
    n(41, 0.93, 9.58, 0.24, 0.032, 69, 2.8, 4.74, 320, 35))
  /// Cucumber, with peel, raw
  static let cucumber = RecipeFood(
    "Cucumber", fdc: 168409,
    n(15, 0.65, 3.63, 0.11, 0.037, 2, 0.5, 1.67, 147, 24), fodmapMaxG: 75, gentle: false)
  /// Peppers, sweet, red, raw
  static let redPepper = RecipeFood(
    "Red bell pepper", fdc: 170108,
    n(26, 0.99, 6.03, 0.3, 0.059, 4, 2.1, 4.2, 211, 26), fodmapMaxG: 43, gentle: false)
  /// Peppers, sweet, green, raw
  static let greenPepper = RecipeFood(
    "Green bell pepper", fdc: 170427,
    n(20, 0.86, 4.64, 0.17, 0.058, 3, 1.7, 2.4, 175, 20), fodmapMaxG: 75, gentle: false)
  /// Spinach, raw
  static let spinach = RecipeFood(
    "Fresh spinach", fdc: 168462,
    n(23, 2.86, 3.63, 0.39, 0.063, 79, 2.2, 0.42, 558, 49), fodmapMaxG: 75)
  /// Lettuce, cos or romaine, raw
  static let romaine = RecipeFood(
    "Romaine lettuce", fdc: 169247,
    n(17, 1.23, 3.29, 0.3, 0.039, 8, 2.1, 1.19, 247, 30), fodmapMaxG: 75, gentle: false)
  /// Arugula, raw
  static let arugula = RecipeFood(
    "Arugula", fdc: 169387,
    n(25, 2.58, 3.65, 0.66, 0.086, 27, 1.6, 2.05, 369, 52), fodmapMaxG: 75, gentle: false)
  /// Kale, raw
  static let kale = RecipeFood(
    "Kale, stems removed", fdc: 168421,
    n(35, 2.92, 4.42, 1.49, 0.178, 53, 4.1, 0.99, 348, 55), fodmapMaxG: 75, gentle: false)
  /// Cabbage, raw
  static let cabbage = RecipeFood(
    "Green cabbage", fdc: 169975,
    n(25, 1.28, 5.8, 0.1, 0.034, 18, 2.5, 3.2, 170, 26), fodmapMaxG: 75, gentle: false)
  /// Cabbage, red, raw
  static let redCabbage = RecipeFood(
    "Red cabbage", fdc: 169977,
    n(31, 1.43, 7.37, 0.16, 0.021, 27, 2.1, 3.83, 243, 30), fodmapMaxG: 75, gentle: false)
  /// Cauliflower, raw
  static let cauliflower = RecipeFood(
    "Cauliflower florets", fdc: 169986,
    n(25, 1.92, 4.97, 0.28, 0.13, 30, 2, 1.91, 299, 44), fodmapMaxG: 0, gentle: false)
  /// Broccoli, raw
  static let broccoli = RecipeFood(
    "Broccoli florets", fdc: 170379,
    n(34, 2.82, 6.64, 0.37, 0.114, 33, 2.6, 1.7, 316, 66), fodmapMaxG: 75, gentle: false)
  /// Beans, snap, green, raw
  static let greenBeans = RecipeFood(
    "Green beans", fdc: 169961,
    n(31, 1.83, 6.97, 0.22, 0.05, 6, 2.7, 3.26, 211, 38), fodmapMaxG: 75, gentle: false)
  /// Eggplant, raw
  static let eggplant = RecipeFood(
    "Eggplant", fdc: 169228,
    n(25, 0.98, 5.88, 0.18, 0.034, 2, 3, 3.53, 229, 24), fodmapMaxG: 75, gentle: false)
  /// Cabbage, chinese (pak-choi), raw
  static let bokChoy = RecipeFood(
    "Bok choy", fdc: 170390,
    n(13, 1.5, 2.18, 0.2, 0.027, 65, 1, 1.18, 252, 37), fodmapMaxG: 75, gentle: false)
  /// Tomatoes, red, ripe, raw, year round average
  static let tomato = RecipeFood(
    "Tomatoes", fdc: 170457,
    n(18, 0.88, 3.89, 0.2, 0.028, 5, 1.2, 2.63, 237, 24), fodmapMaxG: 65, gentle: false)
  /// Tomatoes, red, ripe, canned, packed in tomato juice, no salt added
  static let cannedTomatoes = RecipeFood(
    "Canned tomatoes, no salt added", fdc: 170138,
    n(16, 0.79, 3.47, 0.25, 0.034, 10, 1.9, 2.55, 191, 17), fodmapMaxG: 100, gentle: false)
  /// Onions, raw
  static let onion = RecipeFood(
    "Onion", fdc: 170000,
    n(40, 1.1, 9.34, 0.1, 0.042, 4, 1.7, 4.24, 146, 29), fodmapMaxG: 0, gentle: false)
  /// Onions, young green, tops only
  static let scallionTops = RecipeFood(
    "Scallions, green tops only", fdc: 170006,
    n(27, 0.97, 5.74, 0.47, 0.165, 15, 1.8, 3.91, 159, 25))
  /// Chives, raw
  static let chives = RecipeFood(
    "Fresh chives", fdc: 169994,
    n(30, 3.27, 4.35, 0.73, 0.146, 3, 2.5, 1.85, 296, 58))
  /// Garlic, raw
  static let garlic = RecipeFood(
    "Garlic", fdc: 169230,
    n(149, 6.36, 33.06, 0.5, 0.089, 17, 2.1, 1, 401, 153), fodmapMaxG: 0)
  /// Mushrooms, white, raw
  static let mushrooms = RecipeFood(
    "White mushrooms", fdc: 169251,
    n(22, 3.09, 3.26, 0.34, 0.05, 5, 1, 1.98, 318, 86), fodmapMaxG: 0, gentle: false)
  /// Celery, raw
  static let celery = RecipeFood(
    "Celery", fdc: 169988,
    n(14, 0.69, 2.97, 0.17, 0.042, 80, 1.6, 1.34, 260, 24), fodmapMaxG: 10, gentle: false)
  /// Ginger root, raw
  static let ginger = RecipeFood(
    "Fresh ginger", fdc: 169231,
    n(80, 1.82, 17.77, 0.75, 0.203, 13, 2, 1.7, 415, 34))
  /// Avocados, raw, all commercial varieties
  static let avocado = RecipeFood(
    "Avocado", fdc: 171705,
    n(160, 2, 8.53, 14.66, 2.126, 7, 6.7, 0.66, 485, 52), fodmapMaxG: 30)
  /// Parsley, fresh
  static let parsley = RecipeFood(
    "Fresh parsley", fdc: 170416,
    n(36, 2.97, 6.33, 0.79, 0.132, 56, 3.3, 0.85, 554, 58))
  /// Basil, fresh
  static let basil = RecipeFood(
    "Fresh basil", fdc: 172232,
    n(23, 3.15, 2.65, 0.64, 0.041, 4, 1.6, 0.3, 295, 56))
  /// Coriander (cilantro) leaves, raw
  static let cilantro = RecipeFood(
    "Fresh cilantro", fdc: 169997,
    n(23, 2.13, 3.67, 0.52, 0.014, 46, 2.8, 0.87, 521, 48))
  /// Spearmint, fresh
  static let mint = RecipeFood(
    "Fresh mint", fdc: 173475,
    n(44, 3.29, 8.41, 0.73, 0.191, 30, 6.8, 0, 458, 60))
  /// Dill weed, fresh
  static let dill = RecipeFood(
    "Fresh dill", fdc: 172233,
    n(43, 3.46, 7.02, 1.12, 0.06, 61, 2.1, 0, 738, 66))
}

// MARK: Fruit

extension RecipeFood {
  /// Blueberries, raw
  static let blueberries = RecipeFood(
    "Blueberries", fdc: 171711,
    n(57, 0.74, 14.49, 0.33, 0.028, 1, 2.4, 9.96, 77, 12), fodmapMaxG: 60, gentle: false)
  /// Strawberries, raw
  static let strawberries = RecipeFood(
    "Strawberries", fdc: 167762,
    n(32, 0.67, 7.68, 0.3, 0.015, 1, 2, 4.89, 153, 24), fodmapMaxG: 65, gentle: false)
  /// Raspberries, raw
  static let raspberries = RecipeFood(
    "Raspberries", fdc: 167755,
    n(52, 1.2, 11.94, 0.65, 0.019, 1, 6.5, 4.42, 151, 29), fodmapMaxG: 58, gentle: false)
  /// Cranberries, raw
  static let cranberries = RecipeFood(
    "Cranberries, fresh or frozen", fdc: 171722,
    n(46, 0.46, 11.97, 0.13, 0.008, 2, 3.6, 4.27, 80, 11), fodmapMaxG: 100, gentle: false)
  /// Apples, raw, with skin
  static let apple = RecipeFood(
    "Apple, with skin", fdc: 171688,
    n(52, 0.26, 13.81, 0.17, 0.028, 1, 2.4, 10.39, 107, 11), fodmapMaxG: 0, gentle: false)
  /// Apples, raw, without skin
  static let peeledApple = RecipeFood(
    "Apples, peeled", fdc: 171689,
    n(48, 0.27, 12.76, 0.13, 0.021, 0, 1.3, 10.1, 90, 11), fodmapMaxG: 0)
  /// Applesauce, canned, unsweetened, without added ascorbic acid
  static let applesauce = RecipeFood(
    "Unsweetened applesauce", fdc: 171695,
    n(42, 0.17, 11.27, 0.1, 0.008, 2, 1.1, 9.39, 74, 5), fodmapMaxG: 0)
  /// Bananas, raw
  static let banana = RecipeFood(
    "Banana", fdc: 173944,
    n(89, 1.09, 22.84, 0.33, 0.112, 1, 2.6, 12.23, 358, 22), fodmapMaxG: 35)
  /// Peaches, canned, juice pack, solids and liquids
  static let peaches = RecipeFood(
    "Peach slices canned in juice", fdc: 169930,
    n(44, 0.63, 11.57, 0.03, 0.004, 4, 1.3, 10.27, 128, 17), fodmapMaxG: 0)
  /// Pears, canned, juice pack, solids and liquids
  static let pears = RecipeFood(
    "Pear halves canned in juice", fdc: 169936,
    n(50, 0.34, 12.94, 0.07, 0.004, 4, 1.6, 9.7, 96, 12), fodmapMaxG: 0)
  /// Oranges, raw, all commercial varieties
  static let orange = RecipeFood(
    "Orange segments", fdc: 169097,
    n(47, 0.94, 11.75, 0.12, 0.015, 0, 2.4, 9.35, 181, 14), fodmapMaxG: 130, gentle: false)
  /// Pineapple, raw, all varieties
  static let pineapple = RecipeFood(
    "Fresh pineapple", fdc: 169124,
    n(50, 0.54, 13.12, 0.12, 0.009, 1, 1.4, 9.85, 109, 8), fodmapMaxG: 140, gentle: false)
  /// Lemon juice, raw
  static let lemonJuice = RecipeFood(
    "Lemon juice", fdc: 167747,
    n(22, 0.35, 6.9, 0.24, 0.04, 1, 0.3, 2.52, 103, 8))
  /// Lime juice, raw
  static let limeJuice = RecipeFood(
    "Lime juice", fdc: 168156,
    n(25, 0.42, 8.42, 0.07, 0.008, 2, 0.4, 1.69, 117, 14))
  /// Dates, deglet noor
  static let dates = RecipeFood(
    "Pitted dates", fdc: 171726,
    n(282, 2.45, 75.03, 0.39, 0.032, 2, 8, 63.35, 656, 62), fodmapMaxG: 0, gentle: false)
}

// MARK: Meat, fish and eggs

extension RecipeFood {
  /// Chicken, broiler or fryers, breast, skinless, boneless, meat only, raw
  static let chickenBreast = RecipeFood(
    "Skinless chicken breast", fdc: 171077,
    n(120, 22.5, 0, 2.62, 0.563, 45, 0, 0, 334, 213), kind: .meat)
  /// Chicken, broilers or fryers, dark meat, thigh, meat only, raw
  static let chickenThigh = RecipeFood(
    "Skinless, boneless chicken thighs", fdc: 173627,
    n(121, 19.66, 0, 4.12, 1.097, 95, 0, 0, 242, 185), kind: .meat)
  /// Turkey, ground, 93% lean, 7% fat, raw
  static let groundTurkey = RecipeFood(
    "Ground turkey, 93% lean", fdc: 172850,
    n(150, 18.73, 0, 8.34, 2.17, 69, 0, 0, 213, 193), kind: .meat)
  /// Beef, top sirloin, steak, separable lean only, trimmed to 1/8" fat, select, raw
  static let sirloin = RecipeFood(
    "Top sirloin steak, fat trimmed", fdc: 171804,
    n(127, 22.27, 0, 3.54, 1.307, 56, 0, 0, 357, 211), kind: .meat)
  /// Pork, fresh, loin, tenderloin, separable lean only, raw
  static let porkTenderloin = RecipeFood(
    "Pork tenderloin, fat trimmed", fdc: 168249,
    n(109, 20.95, 0, 2.17, 0.698, 53, 0, 0, 399, 247), kind: .meat)
  /// Fish, salmon, Atlantic, farmed, raw
  static let salmon = RecipeFood(
    "Salmon fillet", fdc: 175167,
    n(208, 20.42, 0, 13.42, 3.05, 59, 0, 0, 363, 240), kind: .seafood, contains: [.fish])
  /// Fish, salmon, pink, canned, without salt, solids with bone and liquid
  static let cannedSalmon = RecipeFood(
    "Canned pink salmon, no salt added", fdc: 174225,
    n(139, 19.78, 0, 6.05, 1.535, 75, 0, 0, 326, 329), kind: .seafood, contains: [.fish])
  /// Fish, cod, Atlantic, raw
  static let cod = RecipeFood(
    "Atlantic cod fillet", fdc: 171955,
    n(82, 17.81, 0, 0.67, 0.131, 54, 0, 0, 413, 203), kind: .seafood, contains: [.fish])
  /// Fish, tilapia, raw
  static let tilapia = RecipeFood(
    "Tilapia fillet", fdc: 175176,
    n(96, 20.08, 0, 1.7, 0.585, 52, 0, 0, 302, 170), kind: .seafood, contains: [.fish])
  /// Fish, tuna, light, canned in water, without salt, drained solids
  static let cannedTuna = RecipeFood(
    "Canned light tuna in water, no salt added, drained", fdc: 171986,
    n(116, 25.51, 0, 0.82, 0.234, 50, 0, 0, 237, 163), kind: .seafood, contains: [.fish])
  /// Crustaceans, shrimp, raw
  static let shrimp = RecipeFood(
    "Peeled shrimp, no added salt or preservatives", fdc: 175179,
    n(85, 20.1, 0, 0.51, 0.101, 119, 0, 0, 264, 214), kind: .seafood, contains: [.shellfish])
  /// Egg, whole, raw, fresh
  static let egg = RecipeFood(
    "Eggs", fdc: 171287,
    n(143, 12.56, 0.72, 9.51, 3.126, 142, 0, 0.37, 138, 198), kind: .animalProduct, contains: [.egg])
  /// Egg, white, raw, fresh
  static let eggWhite = RecipeFood(
    "Egg whites", fdc: 172183,
    n(52, 10.9, 0.73, 0.17, 0, 166, 0, 0.71, 163, 15), kind: .animalProduct, contains: [.egg])
}

// MARK: Dairy

extension RecipeFood {
  /// Milk, lowfat, fluid, 1% milkfat, with added vitamin A and vitamin D
  static let milk = RecipeFood(
    "1% milk, pasteurized", fdc: 170872,
    n(42, 3.37, 4.99, 0.97, 0.633, 44, 0, 5.2, 150, 95), kind: .animalProduct, contains: [.milk], fodmapMaxG: 0)
  /// Yogurt, Greek, plain, nonfat
  static let greekYogurt = RecipeFood(
    "Plain nonfat Greek yogurt", fdc: 170894,
    n(59, 10.19, 3.6, 0.39, 0.117, 36, 0, 3.24, 141, 135), kind: .animalProduct, contains: [.milk], fodmapMaxG: 0)
  /// Cheese, cottage, lowfat, 1% milkfat, no sodium added
  static let cottageCheese = RecipeFood(
    "Low-fat cottage cheese, no salt added", fdc: 168114,
    n(72, 12.4, 2.7, 1, 0.632, 13, 0, 2.7, 86, 134), kind: .animalProduct, contains: [.milk], fodmapMaxG: 40)
  /// Cheese, feta
  static let feta = RecipeFood(
    "Feta, pasteurized", fdc: 173420,
    n(265, 14.21, 3.88, 21.49, 13.3, 1139, 0, 0, 62, 337), kind: .animalProduct, contains: [.milk], fodmapMaxG: 40)
}

// MARK: Beans, soy, nuts and seeds

extension RecipeFood {
  /// Tofu, extra firm, prepared with nigari
  static let tofu = RecipeFood(
    "Extra-firm tofu", fdc: 174290,
    n(83, 9.98, 1.18, 5.26, 0.919, 4, 1, 0.71, 130, 111), contains: [.soy], fodmapMaxG: 170)
  /// Edamame, frozen, prepared
  static let edamame = RecipeFood(
    "Shelled edamame", fdc: 168411,
    n(121, 11.91, 8.91, 5.2, 0.62, 6, 5.2, 2.18, 436, 169), contains: [.soy], fodmapMaxG: 90, gentle: false)
  /// Lentils, raw
  static let lentils = RecipeFood(
    "Green or brown lentils, dry", fdc: 172420,
    n(352, 24.63, 63.35, 1.06, 0.154, 6, 10.7, 2.03, 677, 281), fodmapMaxG: 0, gentle: false)
  /// Lentils, pink or red, raw
  static let redLentils = RecipeFood(
    "Red lentils, dry", fdc: 174284,
    n(358, 23.91, 63.1, 2.17, 0.379, 7, 10.8, 0, 668, 294), fodmapMaxG: 0, gentle: false)
  /// Chickpeas (garbanzo beans, bengal gram), mature seeds, cooked, boiled, without salt
  static let chickpeas = RecipeFood(
    "Chickpeas, cooked or canned with no salt added, drained", fdc: 173757,
    n(164, 8.86, 27.42, 2.59, 0.269, 7, 7.6, 4.8, 291, 168), fodmapMaxG: 0, gentle: false)
  /// Beans, black, mature seeds, cooked, boiled, without salt
  static let blackBeans = RecipeFood(
    "Black beans, cooked or canned with no salt added, drained", fdc: 173735,
    n(132, 8.86, 23.71, 0.54, 0.139, 1, 8.7, 0.32, 355, 140), fodmapMaxG: 0, gentle: false)
  /// Beans, great northern, mature seeds, cooked, boiled, without salt
  static let whiteBeans = RecipeFood(
    "Great northern beans, cooked or canned with no salt added, drained", fdc: 175191,
    n(118, 8.33, 21.09, 0.45, 0.14, 2, 7, 0, 391, 165), fodmapMaxG: 0, gentle: false)
  /// Seeds, chia seeds, dried
  static let chia = RecipeFood(
    "Chia seeds", fdc: 170554,
    n(486, 16.54, 42.12, 30.74, 3.33, 16, 34.4, 0, 407, 860), fodmapMaxG: 24, gentle: false)
  /// Seeds, flaxseed
  static let flax = RecipeFood(
    "Ground flaxseed", fdc: 169414,
    n(534, 18.29, 28.88, 42.16, 3.663, 30, 27.3, 1.55, 813, 642), fodmapMaxG: 15, gentle: false)
  /// Seeds, pumpkin and squash seed kernels, dried
  static let pumpkinSeeds = RecipeFood(
    "Unsalted pumpkin seeds", fdc: 170556,
    n(559, 30.23, 10.71, 49.05, 8.659, 7, 6, 1.4, 809, 1233), fodmapMaxG: 23, gentle: false)
  /// Seeds, sesame seeds, whole, dried
  static let sesameSeeds = RecipeFood(
    "Sesame seeds", fdc: 170150,
    n(573, 17.73, 23.45, 49.67, 6.957, 11, 11.8, 0.3, 468, 629), contains: [.sesame], fodmapMaxG: 11, gentle: false)
  /// Seeds, sesame butter, tahini, type of kernels unspecified
  static let tahini = RecipeFood(
    "Tahini", fdc: 168604,
    n(592, 17.4, 21.5, 53.01, 7.423, 35, 4.7, 0, 459, 790), contains: [.sesame], fodmapMaxG: 30)
  /// Nuts, almonds
  static let almonds = RecipeFood(
    "Unsalted almonds", fdc: 170567,
    n(579, 21.15, 21.55, 49.93, 3.802, 1, 12.5, 4.35, 733, 481), contains: [.treeNut], fodmapMaxG: 12, gentle: false)
  /// Nuts, walnuts, english
  static let walnuts = RecipeFood(
    "Unsalted walnuts", fdc: 170187,
    n(654, 15.23, 13.71, 65.21, 6.126, 2, 6.7, 2.61, 441, 346), contains: [.treeNut], fodmapMaxG: 30, gentle: false)
  /// Nuts, pecans
  static let pecans = RecipeFood(
    "Unsalted pecans", fdc: 170182,
    n(691, 9.17, 13.86, 71.97, 6.18, 0, 9.6, 3.97, 410, 277), contains: [.treeNut], fodmapMaxG: 20, gentle: false)
  /// Nuts, macadamia nuts, dry roasted, without salt added
  static let macadamias = RecipeFood(
    "Unsalted macadamia nuts", fdc: 170179,
    n(718, 7.79, 13.38, 76.08, 11.947, 4, 8, 4.14, 363, 198), contains: [.treeNut], fodmapMaxG: 40, gentle: false)
  /// Peanut butter, smooth style, without salt
  static let peanutButter = RecipeFood(
    "Unsalted smooth peanut butter", fdc: 172470,
    n(598, 22.21, 22.31, 51.36, 10.325, 17, 5, 10.49, 558, 335), contains: [.peanut], fodmapMaxG: 50)
  /// Beverages, almond milk, unsweetened, shelf stable
  static let almondMilk = RecipeFood(
    "Unsweetened almond milk", fdc: 174832,
    n(15, 0.4, 1.31, 0.96, 0.08, 72, 0.2, 0.81, 67, 9), contains: [.treeNut])
}

// MARK: Oils, sweeteners and seasonings

extension RecipeFood {
  /// Oil, olive, salad or cooking
  static let oliveOil = RecipeFood(
    "Olive oil", fdc: 171413,
    n(884, 0, 0, 100, 13.808, 2, 0, 0, 1, 0))
  /// Oil, canola
  static let canolaOil = RecipeFood(
    "Canola oil", fdc: 172336,
    n(884, 0, 0, 100, 7.365, 0, 0, 0, 0, 0))
  /// Oil, sesame, salad or cooking
  static let sesameOil = RecipeFood(
    "Sesame oil", fdc: 171016,
    n(884, 0, 0, 100, 14.2, 0, 0, 0, 0, 0), contains: [.sesame])
  /// Salad dressing, mayonnaise, soybean oil, without salt. US labels don't count refined soybean oil as soy.
  static let mayonnaise = RecipeFood(
    "Mayonnaise, no salt added", fdc: 171418,
    n(717, 1.1, 2.7, 79.4, 11.8, 30, 0, 0, 34, 28), kind: .animalProduct, contains: [.egg])
  /// Syrups, maple
  static let mapleSyrup = RecipeFood(
    "Maple syrup", fdc: 169661,
    n(260, 0.04, 67.04, 0.06, 0.007, 12, 0, 60.46, 212, 2), fodmapMaxG: 50)
  /// Honey
  static let honey = RecipeFood(
    "Honey", fdc: 169640,
    n(304, 0.3, 82.4, 0, 0, 4, 0.2, 82.12, 52, 4), kind: .animalProduct, fodmapMaxG: 7)
  /// Spices, cinnamon, ground
  static let cinnamon = RecipeFood(
    "Ground cinnamon", fdc: 171320,
    n(247, 3.99, 80.59, 1.24, 0.345, 10, 53.1, 2.17, 431, 64))
  /// Spices, cumin seed
  static let cumin = RecipeFood(
    "Ground cumin", fdc: 170923,
    n(375, 17.81, 44.24, 22.27, 1.535, 168, 10.5, 2.25, 1788, 499))
  /// Spices, paprika
  static let paprika = RecipeFood(
    "Paprika", fdc: 171329,
    n(282, 14.14, 53.99, 12.89, 2.14, 68, 34.9, 10.34, 2280, 314))
  /// Spices, turmeric, ground
  static let turmeric = RecipeFood(
    "Ground turmeric", fdc: 172231,
    n(312, 9.68, 67.14, 3.25, 1.838, 27, 22.7, 3.21, 2080, 299))
  /// Spices, pepper, black
  static let blackPepper = RecipeFood(
    "Black pepper", fdc: 170931,
    n(251, 10.39, 63.95, 3.26, 1.392, 20, 25.3, 0.64, 1329, 158))
  /// Spices, oregano, dried
  static let oregano = RecipeFood(
    "Dried oregano", fdc: 171328,
    n(265, 9, 68.92, 4.28, 1.551, 25, 42.5, 4.09, 1260, 148))
  /// Spices, thyme, dried
  static let thyme = RecipeFood(
    "Dried thyme", fdc: 170938,
    n(276, 9.11, 63.94, 7.43, 2.73, 55, 37, 1.71, 814, 201))
  /// Spices, curry powder
  static let curryPowder = RecipeFood(
    "Curry powder, no added salt", fdc: 170924,
    n(325, 14.29, 55.83, 14.01, 1.648, 52, 53.2, 2.76, 1170, 367), fodmapMaxG: 0, gentle: false)
  /// Salt, table
  static let salt = RecipeFood(
    "Iodized table salt", fdc: 173468,
    n(0, 0, 0, 0, 0, 38758, 0, 0, 8, 0))
  /// Soy sauce made from soy (tamari)
  static let tamari = RecipeFood(
    "Gluten-free tamari", fdc: 174278,
    n(60, 10.51, 5.57, 0.1, 0.011, 5586, 0.8, 1.7, 212, 130), contains: [.soy], fodmapMaxG: 40)
  /// Mustard, prepared, yellow
  static let mustard = RecipeFood(
    "Yellow mustard", fdc: 172234,
    n(60, 3.74, 5.83, 3.34, 0.214, 1104, 4, 0.92, 152, 108))
  /// Vinegar, cider
  static let ciderVinegar = RecipeFood(
    "Cider vinegar", fdc: 173469,
    n(21, 0, 0.93, 0, 0, 5, 0, 0.4, 73, 8))
  /// Leavening agents, baking powder, double-acting, sodium aluminum sulfate
  static let bakingPowder = RecipeFood(
    "Baking powder", fdc: 172803,
    n(53, 0, 27.7, 0, 0, 10600, 0.2, 0, 20, 2191))
  /// Cocoa, dry powder, unsweetened
  static let cocoa = RecipeFood(
    "Unsweetened cocoa powder", fdc: 169593,
    n(228, 19.6, 57.9, 13.7, 8.07, 21, 37, 1.75, 1524, 734), fodmapMaxG: 8, gentle: false)
  /// Snacks, popcorn, air-popped (Unsalted)
  static let popcorn = RecipeFood(
    "Air-popped popcorn, unsalted", fdc: 170246,
    n(382, 12, 77.9, 4.2, 0.57, 4, 15.1, 0, 301, 300), gentle: false)
}
