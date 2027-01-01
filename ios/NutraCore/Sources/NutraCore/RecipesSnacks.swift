extension RecipeLibrary {
  static let snacks: [HomeRecipe] = [
    applePeanut, yogurtParfait, paprikaChickpeas, herbPopcorn, bakedApples, dateBites, carrotHummus, snackEggs,
    limeEdamame, orangeWalnut, recoverySmoothie, pineappleMint, peachRice, cucumberRounds,
  ]

  private static let applePeanut = HomeRecipe(
    "apple-peanut-butter", "Apple slices with peanut butter",
    "Crisp, creamy and ready in three minutes.", .snack, servings: 2, minutes: 3,
    for: "t2_diabetes t1_diabetes heart_disease high_cholesterol hypertension weight_loss pregnancy hypothyroid",
    [
      .init(.apple, 182, 1, "medium"),
      .init(.peanutButter, 32, 2, "tbsp"),
      .init(.cinnamon, 0.6, 0.25, "tsp"),
    ],
    steps: ["Core and slice the apple.", "Spread or dip with the peanut butter and dust with the cinnamon."],
    tips: [
      "t2_diabetes": "The fat and protein slow the sugar from the apple.",
      "hypertension": "Pick peanut butter whose only ingredient is peanuts.",
    ])

  private static let yogurtParfait = HomeRecipe(
    "strawberry-yogurt-pumpkin-seeds", "Greek yogurt with strawberries and pumpkin seeds",
    "Protein and crunch without added sugar.", .snack, servings: 2, minutes: 5,
    for: "t2_diabetes t1_diabetes weight_loss pregnancy bodybuilding hypertension heart_disease high_cholesterol liver hypothyroid",
    mediterranean: true,
    [
      .init(.greekYogurt, 327, 1.333, "cup"),
      .init(.strawberries, 125, 0.75, "cup"),
      .init(.pumpkinSeeds, 16, 2, "tbsp"),
    ],
    steps: ["Spoon the yogurt into two bowls.", "Top with the sliced strawberries and pumpkin seeds."],
    tips: [
      "bodybuilding": "Slow-digesting milk protein makes this a good evening snack.",
      "liver": "Have it before bed to shorten the overnight fast.",
      "hypothyroid": "Calcium blocks thyroid tablets, so keep yogurt 4 hours from your dose.",
      "pregnancy": "Use pasteurized yogurt and wash the berries well.",
    ])

  private static let paprikaChickpeas = HomeRecipe(
    "paprika-roasted-chickpeas", "Paprika roasted chickpeas",
    "Crunchy, smoky and full of fiber.", .snack, servings: 4, minutes: 40,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes pregnancy weight_loss", mediterranean: true,
    [
      .init(.chickpeas, 246, 1.5, "cup"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.paprika, 2.3, 1, "tsp"),
      .init(.cumin, 1, 0.5, "tsp"),
    ],
    steps: [
      "Heat the oven to 400°F (200°C). Pat the chickpeas very dry with a towel.",
      "Toss with the oil and spices on a tray and roast for 30 to 35 minutes, shaking once, until crisp.",
      "Let them cool on the tray: they crisp up more. Eat the same day.",
    ],
    tips: ["high_cholesterol": "A good swap for chips: soluble fiber in place of saturated fat."])

  private static let herbPopcorn = HomeRecipe(
    "herb-popcorn", "Herb popcorn",
    "Air-popped corn with olive oil and dried herbs instead of salt.", .snack, servings: 2, minutes: 5,
    for: "ckd weight_loss hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes ibs",
    [
      .init(.popcorn, 32, 4, "cup"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.oregano, 0.5, 0.5, "tsp"),
      .init(.paprika, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Pop plain kernels in an air popper, or in a covered pan with the oil.",
      "Toss with the oil, if you haven't used it, and the herbs while still warm.",
    ],
    tips: [
      "ckd": "Low in potassium and phosphorus at this portion. Skip microwave bags: they are salty.",
      "t2_diabetes": "A whole grain with only about 10 g of net carbs a serving.",
    ])

  private static let bakedApples = HomeRecipe(
    "soft-cinnamon-apples", "Soft cinnamon apples",
    "Peeled apples cooked until spoon-tender.", .snack, servings: 3, minutes: 20,
    for: "ckd eoe ibd hypertension heart_disease high_cholesterol",
    [
      .init(.peeledApple, 375, 3, "small"),
      .init(.mapleSyrup, 20, 1, "tbsp"),
      .init(.canolaOil, 4.5, 1, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.cinnamon, 2.6, 1, "tsp"),
    ],
    steps: [
      "Peel, core and dice the apples.",
      "Cook with everything else and 1/4 cup of water, covered, over low heat for 15 minutes, until very soft.",
      "Serve warm, or chill for up to 3 days.",
    ],
    tips: [
      "ckd": "Apples are one of the lower-potassium fruits.",
      "ibd": "Peeling and cooking make apples much easier to digest. Mash them during a flare.",
      "eoe": "Made without all six common trigger foods.",
    ])

  private static let dateBites = HomeRecipe(
    "date-oat-bites", "Date and oat energy bites",
    "No-bake fuel for long rides and runs.", .snack, servings: 8, minutes: 15,
    for: "endurance pregnancy high_cholesterol heart_disease",
    [
      .init(.dates, 147, 1, "cup"),
      .init(.oats, 120, 1.5, "cup"),
      .init(.peanutButter, 64, 4, "tbsp"),
      .init(.cocoa, 10.8, 2, "tbsp"),
      .init(.chia, 12, 1, "tbsp"),
    ],
    steps: [
      "Soak the dates in hot water for 5 minutes and drain.",
      "Blend all the ingredients in a food processor until they clump, adding a little water if dry.",
      "Roll into 16 balls and chill. Keep in the fridge for a week. A serving is two.",
    ],
    tips: [
      "endurance": "Two bites have about 25 g of carbs. Try them in training before you use them in a race.",
      "celiac": "Use only oats labeled gluten-free.",
    ])

  private static let carrotHummus = HomeRecipe(
    "lemon-hummus-carrots", "Lemon hummus with carrot sticks",
    "Blended at home, so you decide how much salt goes in.", .snack, servings: 6, minutes: 10,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes weight_loss pregnancy", mediterranean: true,
    [
      .init(.chickpeas, 246, 1.5, "cup"),
      .init(.tahini, 30, 2, "tbsp"),
      .init(.lemonJuice, 45, 3, "tbsp"),
      .init(.garlic, 3, 1, "clove"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.carrot, 366, 6, "medium"),
    ],
    steps: [
      "Blend the chickpeas, tahini, lemon juice, garlic, oil and 3 tbsp of water until smooth.",
      "Cut the carrots into sticks and serve with the hummus.",
    ],
    tips: [
      "hypertension": "Store-bought hummus has far more sodium: compare labels.",
      "pregnancy": "Make it fresh, keep it cold and finish it within 2 days.",
    ])

  private static let snackEggs = HomeRecipe(
    "boiled-eggs-green-pepper", "Boiled eggs with pepper strips",
    "A filling snack with almost no carbs.", .snack, servings: 2, minutes: 15,
    for: "t2_diabetes t1_diabetes weight_loss ibs hypothyroid pregnancy bodybuilding liver",
    [
      .init(.egg, 200, 4, "large"),
      .init(.greenPepper, 119, 1, "medium"),
      .init(.paprika, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Cover the eggs with cold water, bring to a boil, then cook for 10 to 12 minutes, until the yolks are firm.",
      "Cool in cold water and peel. Halve them and dust with the paprika.",
      "Serve with the sliced pepper.",
    ],
    tips: [
      "pregnancy": "Cook until the yolks are hard all the way through.",
      "ibs": "Keep to this amount of pepper a serving.",
    ])

  private static let limeEdamame = HomeRecipe(
    "lime-sesame-edamame", "Lime and sesame edamame",
    "Young soybeans with plenty of plant protein.", .snack, servings: 2, minutes: 8,
    for: "bodybuilding high_cholesterol heart_disease hypertension t2_diabetes t1_diabetes weight_loss pregnancy",
    [
      .init(.edamame, 233, 1.5, "cup"),
      .init(.limeJuice, 15, 1, "tbsp"),
      .init(.sesameSeeds, 9, 1, "tbsp"),
    ],
    steps: ["Boil the frozen edamame for 5 minutes and drain.", "Toss with the lime juice and sesame seeds."],
    tips: [
      "high_cholesterol": "Soy protein in place of meat or cheese can lower LDL a little.",
      "hypothyroid": "Soy can block thyroid tablets: keep it 4 hours from your dose.",
    ])

  private static let orangeWalnut = HomeRecipe(
    "orange-walnut-cup", "Orange and walnut cup",
    "Juicy orange with a handful of walnuts.", .snack, servings: 2, minutes: 5,
    for: "ibs heart_disease high_cholesterol hypertension pregnancy", mediterranean: true,
    [
      .init(.orange, 260, 2, "medium"),
      .init(.walnuts, 24, 0.25, "cup"),
      .init(.cinnamon, 0.6, 0.25, "tsp"),
    ],
    steps: ["Peel the oranges and cut them into pieces.", "Scatter with the chopped walnuts and the cinnamon."],
    tips: ["ibs": "One medium orange and a small handful of walnuts is a low-FODMAP serving."])

  private static let recoverySmoothie = HomeRecipe(
    "banana-recovery-smoothie", "Banana and blueberry recovery smoothie",
    "Milk protein and fruit sugar for the hour after training.", .snack, servings: 2, minutes: 5,
    for: "bodybuilding endurance",
    [
      .init(.milk, 366, 1.5, "cup"),
      .init(.greekYogurt, 245, 1, "cup"),
      .init(.banana, 236, 2, "medium"),
      .init(.blueberries, 148, 1, "cup"),
    ],
    steps: ["Blend everything until smooth, with a few ice cubes if you like it cold.", "Drink right away."],
    tips: [
      "endurance": "Add a tablespoon of honey after very long sessions.",
      "bodybuilding": "Half the recipe has about 20 g of protein.",
    ])

  private static let pineappleMint = HomeRecipe(
    "pineapple-mint-cup", "Pineapple and mint cup",
    "Cold, sweet and low in sodium and phosphorus.", .snack, servings: 2, minutes: 5,
    for: "ckd eoe ibs hypertension",
    [
      .init(.pineapple, 248, 1.5, "cup"),
      .init(.mint, 6, 1, "tbsp"),
      .init(.limeJuice, 15, 1, "tbsp"),
    ],
    steps: ["Dice the pineapple.", "Toss with the chopped mint and lime juice. Chill for 10 minutes if you have time."],
    tips: [
      "ckd": "Pineapple is a lower-potassium fruit. Keep to this portion.",
      "eoe": "Made without all six common trigger foods.",
    ])

  private static let peachRice = HomeRecipe(
    "peach-rice-pudding", "Dairy-free peach rice pudding",
    "Soft rice and peaches: a good bedtime snack.", .snack, servings: 3, minutes: 35,
    for: "ibd eoe liver ckd",
    [
      .init(.whiteRice, 93, 0.5, "cup"),
      .init(.peaches, 250, 1, "cup"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.mapleSyrup, 10, 0.5, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Simmer the rice in 3 cups of water for 25 minutes, stirring often, until very soft.",
      "Blend or finely chop the peaches with their juice.",
      "Stir in with the oil, maple syrup and cinnamon. Serve warm or cold within 2 days.",
    ],
    tips: [
      "liver": "A late-evening snack with carbs helps prevent low blood sugar and muscle loss overnight.",
      "ibd": "Smooth and low in fiber for a flare.",
      "ckd": "Canned peaches have less potassium than fresh ones.",
    ])

  private static let cucumberRounds = HomeRecipe(
    "cucumber-salmon-rounds", "Cucumber rounds with salmon",
    "Canned salmon, dill and lemon on crisp cucumber.", .snack, servings: 2, minutes: 8,
    for: "t2_diabetes t1_diabetes weight_loss hypothyroid liver hypertension heart_disease high_cholesterol pregnancy bodybuilding ibs",
    mediterranean: true,
    [
      .init(.cannedSalmon, 142, 5, "oz"),
      .init(.cucumber, 150, 0.5, "medium"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.dill, 2, 0.25, "cup"),
      .init(.oliveOil, 4.5, 1, "tsp"),
    ],
    steps: ["Mash the drained salmon with the lemon juice, dill and oil.", "Slice the cucumber thickly and spoon the salmon on top."],
    tips: [
      "pregnancy": "Canned salmon is already cooked. Don't swap in cold-smoked salmon.",
      "hypothyroid": "A snack with iodine and selenium.",
    ])
}
