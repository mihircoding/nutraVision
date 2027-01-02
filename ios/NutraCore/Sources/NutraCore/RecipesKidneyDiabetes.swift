/// For kidney disease together with diabetes: few carbs, modest protein, and low in sodium, potassium and phosphorus.
/// That leaves fat for the energy, so it comes from oils, nuts and egg-based mayonnaise, all low in saturated fat.
extension RecipeLibrary {
  static let kidneyDiabetes: [HomeRecipe] = [
    cornmealEggWhites, chickenBreakfastSkillet, pecanFrenchToast, cabbageEggWhiteRice, chickenSlawPita,
    shrimpSquash, chickenRiceSoup, tilapiaGreenBeans, chickenPolenta, porkRedCabbage, beefRiceNoodles,
    macadamiaBlueberries, oreganoPitaChips, zucchiniPolentaBites,
  ]

  // MARK: Breakfast

  private static let cornmealEggWhites = HomeRecipe(
    "pepper-polenta-egg-whites", "Creamy polenta with peppery egg whites",
    "Soft cornmeal under egg whites, sweet pepper and chives.", .breakfast, servings: 2, minutes: 20,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol ibs hypothyroid weight_loss",
    [
      .init(.cornmeal, 46, 0.3, "cup"),
      .init(.eggWhite, 198, 6, "large"),
      .init(.redPepper, 75, 0.5, "cup"),
      .init(.oliveOil, 47, 3.5, "tbsp"),
      .init(.chives, 6, 2, "tbsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Whisk the cornmeal into 1 1/2 cups of cold water. Simmer for 10 minutes, whisking often, until thick, then stir in half the oil.",
      "Soften the finely diced pepper in the rest of the oil over medium heat for 5 minutes.",
      "Pour in the egg whites and stir until completely set, with no liquid left (160°F / 71°C).",
      "Spoon the egg whites over the polenta and finish with the chives and black pepper.",
    ],
    tips: [
      "ckd": "Egg white is a low-phosphorus protein. Cooking cornmeal in water rather than milk keeps phosphorus down too.",
      "t2_diabetes": "Measure the cornmeal: nearly all the carbs come from it.",
      "t1_diabetes": "Count the carbs shown below. Cornmeal cooked this soft can raise blood sugar quickly.",
    ])

  private static let chickenBreakfastSkillet = HomeRecipe(
    "soft-chicken-rice-breakfast", "Soft chicken and rice breakfast skillet",
    "A savory start with thyme, tender zucchini and carrot.", .breakfast, servings: 2, minutes: 30,
    for: "ckd t2_diabetes t1_diabetes eoe ibd ibs hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.chickenThigh, 128, 4.5, "oz"),
      .init(.whiteRice, 62, 0.333, "cup"),
      .init(.zucchini, 93, 0.75, "cup"),
      .init(.carrot, 61, 1, "medium"),
      .init(.canolaOil, 40, 3, "tbsp"),
      .init(.scallionTops, 12, 2, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
    ],
    steps: [
      "Simmer the rice in 1 cup of water, covered, for 20 minutes, until very soft.",
      "Peel and finely dice the zucchini and carrot. Cook them in half the oil with a splash of water, covered, for 10 minutes, until soft.",
      "Add the chicken in small pieces with the thyme and cook for 6 to 8 minutes, until it reaches 165°F (74°C).",
      "Stir in the rice, the rest of the oil and the finely cut scallion tops.",
    ],
    tips: [
      "ckd": "The portion of chicken is small on purpose. On dialysis you may need more: ask your dietitian.",
      "eoe": "Made without all six common trigger foods. Cut the chicken small and keep it moist.",
      "ibd": "Leave out the scallion tops during a flare or with a stricture.",
      "t2_diabetes": "The carbs are nearly all from the rice, so measure it dry.",
    ])

  private static let pecanFrenchToast = HomeRecipe(
    "pecan-blueberry-french-toast", "Cinnamon French toast with blueberries and pecans",
    "Dipped in egg whites, fried in oil and topped with fruit instead of syrup.", .breakfast, servings: 2, minutes: 15,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.whiteBread, 87, 3, "slice"),
      .init(.eggWhite, 132, 4, "large"),
      .init(.blueberries, 74, 0.5, "cup"),
      .init(.pecans, 27, 0.25, "cup"),
      .init(.canolaOil, 20, 1.5, "tbsp"),
      .init(.cinnamon, 2.6, 1, "tsp"),
    ],
    steps: [
      "Whisk the egg whites with the cinnamon and 2 tbsp of water. Soak the bread in it for a minute on each side.",
      "Fry in the oil over medium heat for 3 to 4 minutes a side, until browned and set right through (160°F / 71°C).",
      "Warm the blueberries in the pan for a minute, until juicy.",
      "Cut each slice in half and share out. Top with the blueberries and chopped pecans.",
    ],
    tips: [
      "ckd": "White bread has less potassium and phosphorus than whole-wheat. Check the label for added phosphates (\"phos\").",
      "t2_diabetes": "The berries sweeten it, so skip the syrup.",
      "hypertension": "Most of the sodium is in the bread: pick one under 150 mg a slice.",
    ])

  // MARK: Lunch

  private static let cabbageEggWhiteRice = HomeRecipe(
    "cabbage-egg-white-fried-rice", "Cabbage and egg-white fried rice",
    "More vegetables than rice, with ginger and toasted sesame.", .lunch, servings: 2, minutes: 25,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol ibs hypothyroid weight_loss",
    [
      .init(.whiteRice, 62, 0.333, "cup"),
      .init(.eggWhite, 231, 7, "large"),
      .init(.cabbage, 134, 1.5, "cup"),
      .init(.carrot, 30.5, 0.5, "medium"),
      .init(.scallionTops, 12, 2, "tbsp"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.canolaOil, 27, 2, "tbsp"),
      .init(.sesameOil, 13.5, 3, "tsp"),
    ],
    steps: [
      "Cook the rice in 3/4 cup of water, covered, for 15 to 18 minutes, then spread it on a plate to cool a little.",
      "Scramble the egg whites in a third of the canola oil until completely set (160°F / 71°C). Set aside.",
      "Stir-fry the shredded cabbage, grated carrot and ginger in the rest of the canola oil for 5 minutes.",
      "Add the rice and egg whites and toss until hot. Finish with the sesame oil and scallion tops.",
    ],
    tips: [
      "ckd": "No soy sauce: one tablespoon has about 900 mg of sodium. Ginger and sesame do the work instead.",
      "ibs": "Use only the green part of the scallions.",
      "t1_diabetes": "Count the rice, and note that the fat can slow the rise.",
    ])

  private static let chickenSlawPita = HomeRecipe(
    "chicken-slaw-half-pita", "Chicken and crunchy slaw in half a pita",
    "Lemony cabbage and cucumber with a little chicken, tucked into bread.", .lunch, servings: 2, minutes: 20,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.chickenBreast, 99, 3.5, "oz"),
      .init(.whitePita, 60, 1, "large"),
      .init(.cabbage, 89, 1, "cup"),
      .init(.cucumber, 52, 0.5, "cup"),
      .init(.mayonnaise, 27.6, 2, "tbsp"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.dill, 4, 0.5, "cup"),
    ],
    steps: [
      "Cut the chicken into thin strips. Cook in the oil for 6 to 8 minutes, until it reaches 165°F (74°C), and keep the oil from the pan.",
      "Mix the mayonnaise with the lemon juice, chopped dill and the pan oil. Toss with the shredded cabbage and sliced cucumber.",
      "Halve the pita, open the pockets and fill them with the slaw and chicken.",
    ],
    tips: [
      "ckd": "Use mayonnaise with no added salt: regular has about 20 times the sodium.",
      "hypertension": "Nearly all the sodium is in the pita. Compare labels.",
      "t2_diabetes": "Half a pita is the portion that keeps the carbs low.",
    ])

  private static let shrimpSquash = HomeRecipe(
    "basil-shrimp-spaghetti-squash", "Basil shrimp with spaghetti squash",
    "Golden strands of squash take the place of noodles.", .lunch, servings: 2, minutes: 45,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    mediterranean: true,
    [
      .init(.shrimp, 142, 5, "oz"),
      .init(.spaghettiSquash, 404, 4, "cup"),
      .init(.oliveOil, 47, 3.5, "tbsp"),
      .init(.garlic, 6, 2, "clove"),
      .init(.basil, 12, 0.5, "cup"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Halve the squash, scoop out the seeds and bake cut side down at 400°F (200°C) for 35 minutes, until a fork pulls it into strands.",
      "Cook the shrimp and sliced garlic in 1 tbsp of the oil for 2 minutes a side, until pink and firm (145°F / 63°C).",
      "Toss the strands with the shrimp, lemon juice, pepper, torn basil and the rest of the oil.",
    ],
    tips: [
      "ckd": "Spaghetti squash has about a third of the potassium of butternut. Pick shrimp with no added phosphates or salt.",
      "t1_diabetes": "Low in carbs, so you may need a measured serving of bread or fruit with it.",
    ])

  private static let chickenRiceSoup = HomeRecipe(
    "thyme-chicken-carrot-rice-soup", "Thyme chicken soup with carrot and rice",
    "Simmered in water with herbs, so there is no salty broth.", .lunch, servings: 3, minutes: 40,
    for: "ckd t2_diabetes t1_diabetes eoe ibd ibs hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.chickenThigh, 200, 7, "oz"),
      .init(.whiteRice, 93, 0.5, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.oliveOil, 60, 4.5, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.thyme, 1.5, 1.5, "tsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
    ],
    steps: [
      "Peel and finely dice the carrot and zucchini. Warm them in 1 tbsp of the oil for 5 minutes.",
      "Add the chicken, rice, thyme and 5 cups of water. Simmer for 25 minutes, until the rice and vegetables are very soft.",
      "Lift out the chicken, check it has reached 165°F (74°C) and shred it finely.",
      "Return it to the pot with the rest of the oil, the lemon juice and chopped parsley.",
    ],
    tips: [
      "ckd": "If fluids are limited, count the broth or use less water.",
      "ibd": "Leave out the parsley if you have a stricture.",
      "eoe": "Made without all six common trigger foods. Shred the chicken finely.",
      "t2_diabetes": "The rice carries most of the carbs, so share the pot into three equal bowls.",
    ])

  // MARK: Dinner

  private static let tilapiaGreenBeans = HomeRecipe(
    "lemon-tilapia-green-beans", "Lemon tilapia with green beans and rice",
    "Quick pan-fried fish with a warm lemon and dill oil.", .dinner, servings: 2, minutes: 30,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol ibs hypothyroid weight_loss",
    mediterranean: true,
    [
      .init(.tilapia, 156, 5.5, "oz"),
      .init(.whiteRice, 62, 0.333, "cup"),
      .init(.greenBeans, 100, 1, "cup"),
      .init(.oliveOil, 47, 3.5, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.dill, 2, 0.25, "cup"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Cook the rice in 3/4 cup of water, covered, for 15 to 18 minutes.",
      "Boil the green beans for 5 minutes, until soft, and drain them well.",
      "Pepper the fish and fry in 1 tbsp of the oil for 3 minutes a side, until it flakes and reaches 145°F (63°C).",
      "Warm the rest of the oil with the lemon juice and dill, and pour it over everything.",
    ],
    tips: [
      "ckd": "Boiling and draining the beans removes some of their potassium.",
      "ibs": "Keep to this amount of green beans a serving.",
      "t2_diabetes": "Measure the rice dry: this is 2 1/2 tablespoons a person.",
    ])

  private static let chickenPolenta = HomeRecipe(
    "herbed-chicken-polenta", "Soft herbed chicken over polenta",
    "Slow-simmered chicken and zucchini on smooth, golden cornmeal.", .dinner, servings: 2, minutes: 40,
    for: "ckd t2_diabetes t1_diabetes eoe ibd ibs hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.chickenThigh, 156, 5.5, "oz"),
      .init(.cornmeal, 65, 0.4, "cup"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.oliveOil, 40, 3, "tbsp"),
      .init(.oregano, 1, 1, "tsp"),
      .init(.basil, 6, 0.25, "cup"),
      .init(.lemonJuice, 15, 1, "tbsp"),
    ],
    steps: [
      "Peel and dice the zucchini. Cut the chicken small and brown both in 1 tbsp of the oil with the oregano for 5 minutes.",
      "Add 1/2 cup of water, cover and simmer for 15 minutes, until soft and the chicken reaches 165°F (74°C).",
      "Whisk the cornmeal into 2 cups of cold water and simmer for 10 minutes, whisking, until thick and smooth. Stir in the rest of the oil.",
      "Spoon the chicken over the polenta and finish with the lemon juice and finely cut basil.",
    ],
    tips: [
      "ckd": "Polenta is lower in potassium than potatoes, and in phosphorus than whole grains.",
      "celiac": "Corn has no gluten, but check that the cornmeal is labeled gluten-free.",
      "ibd": "Choose fine cornmeal and cook it until smooth.",
      "eoe": "Made without all six common trigger foods. The sauce keeps every bite moist.",
    ])

  private static let porkRedCabbage = HomeRecipe(
    "pork-braised-red-cabbage", "Pork with sweet-and-sour red cabbage",
    "Thin slices of tenderloin with cabbage, apple and cider vinegar.", .dinner, servings: 3, minutes: 40,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.porkTenderloin, 200, 7, "oz"),
      .init(.redCabbage, 178, 2, "cup"),
      .init(.peeledApple, 125, 1, "small"),
      .init(.whiteRice, 62, 0.333, "cup"),
      .init(.canolaOil, 67, 5, "tbsp"),
      .init(.ciderVinegar, 30, 2, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Cook the rice in 3/4 cup of water, covered, for 15 to 18 minutes.",
      "Soften the shredded cabbage in 3 tbsp of the oil for 5 minutes. Add the diced apple, vinegar, cinnamon and 1/2 cup of water, cover and simmer for 20 minutes.",
      "Slice the pork thinly, season with the pepper and fry in the rest of the oil for 2 to 3 minutes a side, until it reaches 145°F (63°C). Rest for 3 minutes.",
      "Serve the pork over the cabbage and rice.",
    ],
    tips: [
      "ckd": "Choose fresh pork without added solution: \"enhanced\" pork has added salt and phosphates.",
      "t2_diabetes": "A little apple gives the sweetness that usually comes from sugar.",
    ])

  private static let beefRiceNoodles = HomeRecipe(
    "pepper-beef-rice-noodles", "Gluten-free pepper beef with rice noodles",
    "A quick stir-fry with ginger and lime in place of soy sauce.", .dinner, servings: 2, minutes: 25,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol ibs hypothyroid weight_loss",
    [
      .init(.sirloin, 142, 5, "oz"),
      .init(.riceNoodles, 57, 2, "oz"),
      .init(.greenPepper, 119, 1, "medium"),
      .init(.redPepper, 50, 0.333, "cup"),
      .init(.canolaOil, 40, 3, "tbsp"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.scallionTops, 12, 2, "tbsp"),
    ],
    steps: [
      "Soak or boil the noodles as the pack says, then drain and rinse.",
      "Slice the beef thinly. Fry in 1 tbsp of the oil over high heat for 2 to 3 minutes, until it reaches at least 145°F (63°C). Set aside.",
      "Stir-fry the sliced peppers and ginger in the rest of the oil for 4 minutes.",
      "Toss in the noodles, beef, lime juice and scallion tops until hot.",
    ],
    tips: [
      "ckd": "Peppers are among the lower-potassium vegetables, and lime replaces salty sauces.",
      "ibs": "Keep to this amount of pepper a serving, and use only the green part of the scallions.",
      "celiac": "Check that the noodles say gluten-free.",
    ])

  // MARK: Snacks

  private static let macadamiaBlueberries = HomeRecipe(
    "macadamia-blueberry-cup", "Blueberries with macadamia nuts",
    "Two ingredients and a pinch of cinnamon, rich and filling.", .snack, servings: 2, minutes: 2,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol ibs hypothyroid weight_loss",
    [
      .init(.macadamias, 53, 0.4, "cup"),
      .init(.blueberries, 111, 0.75, "cup"),
      .init(.cinnamon, 0.6, 0.25, "tsp"),
    ],
    steps: ["Chop the nuts roughly.", "Share the blueberries between two cups and top with the nuts and cinnamon."],
    tips: [
      "ckd": "Macadamias are among the nuts lowest in potassium and phosphorus. Buy them unsalted and keep to this portion.",
      "ibs": "Keep to this amount of blueberries a serving.",
      "t2_diabetes": "The fat in the nuts slows the sugar from the berries.",
    ])

  private static let oreganoPitaChips = HomeRecipe(
    "oregano-pita-chips-cucumber", "Oregano pita chips with cucumber",
    "Crisp home-baked chips with a cool, lemony side.", .snack, servings: 3, minutes: 15,
    for: "ckd t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    mediterranean: true,
    [
      .init(.whitePita, 60, 1, "large"),
      .init(.oliveOil, 40, 3, "tbsp"),
      .init(.cucumber, 156, 1.5, "cup"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.oregano, 1, 1, "tsp"),
    ],
    steps: [
      "Cut the pita into 12 wedges, toss with half the oil and the oregano, and bake at 375°F (190°C) for 8 to 10 minutes, until crisp.",
      "Slice the cucumber and dress it with the lemon juice and the rest of the oil.",
      "Eat the chips with the cucumber, scooping up the dressing.",
    ],
    tips: [
      "ckd": "Shop-bought pita chips have several times the sodium.",
      "t2_diabetes": "Four chips are one portion.",
    ])

  private static let zucchiniPolentaBites = HomeRecipe(
    "zucchini-polenta-bites", "Soft zucchini polenta bites",
    "Mild little squares to eat warm or cold.", .snack, servings: 4, minutes: 30,
    for: "ckd t2_diabetes t1_diabetes eoe ibd ibs hypertension heart_disease high_cholesterol hypothyroid weight_loss",
    [
      .init(.cornmeal, 80, 0.5, "cup"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.oliveOil, 40, 3, "tbsp"),
      .init(.chives, 6, 2, "tbsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
    ],
    steps: [
      "Peel and finely grate the zucchini. Cook it in 1 tbsp of the oil for 5 minutes, until soft.",
      "Add 1 3/4 cups of cold water and whisk in the cornmeal. Simmer for 10 minutes, whisking, until very thick.",
      "Stir in the chives, lemon juice and the rest of the oil. Spread in an oiled dish and cool until set.",
      "Cut into 12 squares. Keep in the fridge for up to 3 days.",
    ],
    tips: [
      "ckd": "Low in sodium, potassium and phosphorus. Three squares are one portion.",
      "eoe": "Made without all six common trigger foods, and soft enough to eat slowly.",
      "ibd": "Leave out the chives during a flare or with a stricture.",
      "t1_diabetes": "Count the carbs of three squares, shown below.",
    ])
}
