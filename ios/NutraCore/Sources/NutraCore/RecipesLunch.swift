extension RecipeLibrary {
  static let lunches: [HomeRecipe] = [
    chickpeaQuinoa, tunaBean, redLentilSoup, gingerChickenRice, turkeyRiceSoup, cabbageChickenRice, cauliflowerSoup,
    eggPita, blackBeanBowl, shrimpAvocado, salmonPotato, tofuPeanutBowl, chickenButternut, whiteBeanKale,
  ]

  private static let chickpeaQuinoa = HomeRecipe(
    "lemon-chickpea-quinoa-salad", "Lemon chickpea and quinoa salad",
    "A bright salad that keeps for three days in the fridge.", .lunch, servings: 4, minutes: 25,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes pregnancy weight_loss", mediterranean: true,
    [
      .init(.quinoa, 85, 0.5, "cup"),
      .init(.chickpeas, 246, 1.5, "cup"),
      .init(.cucumber, 208, 2, "cup"),
      .init(.tomato, 185, 1.5, "medium"),
      .init(.feta, 50, 0.333, "cup"),
      .init(.parsley, 20, 0.333, "cup"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.lemonJuice, 45, 3, "tbsp"),
    ],
    steps: [
      "Simmer the quinoa in 1 cup of water for 15 minutes, until tender. Spread it on a plate to cool.",
      "Dice the cucumber and tomato and chop the parsley.",
      "Toss everything with the oil and lemon juice, and crumble the feta over the top.",
    ],
    tips: [
      "pregnancy": "Use feta made from pasteurized milk: the label says so. Rinse the vegetables and parsley well.",
      "hypertension": "Use chickpeas canned with no salt added. Regular ones add more than 100 mg of sodium a serving.",
      "t1_diabetes": "Count the carbs shown below. The chickpeas digest slowly.",
    ])

  private static let tunaBean = HomeRecipe(
    "tuna-white-bean-salad", "Tuna, white bean and arugula salad",
    "Pantry fish and beans with lemon and red pepper.", .lunch, servings: 2, minutes: 10,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes weight_loss hypothyroid bodybuilding pregnancy liver",
    mediterranean: true,
    [
      .init(.cannedTuna, 220, 2, "can"),
      .init(.whiteBeans, 177, 1, "cup"),
      .init(.arugula, 60, 3, "cup"),
      .init(.redPepper, 75, 0.5, "cup"),
      .init(.celery, 50, 0.5, "cup"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
    ],
    steps: [
      "Drain the tuna and beans.",
      "Chop the pepper and celery finely.",
      "Toss with the oil and lemon juice, then fold in the tuna and arugula.",
    ],
    tips: [
      "pregnancy": "Canned light tuna is low in mercury: 2 to 3 servings a week is fine. Skip bigeye, and limit white (albacore) tuna to one.",
      "hypothyroid": "Tuna is rich in selenium, which the thyroid needs.",
      "bodybuilding": "Over 30 g of protein with no cooking.",
    ])

  private static let redLentilSoup = HomeRecipe(
    "red-lentil-carrot-soup", "Red lentil and carrot soup",
    "A thick, gently spiced soup from the pantry.", .lunch, servings: 4, minutes: 35,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes pregnancy weight_loss liver",
    [
      .init(.redLentils, 144, 0.75, "cup"),
      .init(.carrot, 192, 1.5, "cup"),
      .init(.cannedTomatoes, 240, 1, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 6, 2, "clove"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.cumin, 4.2, 2, "tsp"),
      .init(.turmeric, 1.5, 0.5, "tsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
    ],
    steps: [
      "Soften the chopped onion and carrot in the oil for 6 minutes. Add the garlic and spices for 1 minute.",
      "Add the rinsed lentils, tomatoes and 5 cups of water. Simmer for 20 minutes, until the lentils fall apart.",
      "Blend half if you like it smooth, then stir in the lemon juice.",
    ],
    tips: [
      "pregnancy": "Lentils bring folate and iron, and the lemon's vitamin C helps you absorb the iron.",
      "t2_diabetes": "About two carb servings a bowl, so you don't need bread with it.",
      "liver": "Plant protein is well tolerated in cirrhosis. Keep it salt-free.",
      "celiac": "Pick over and rinse the lentils: stray wheat or barley grains turn up in them.",
    ])

  private static let gingerChickenRice = HomeRecipe(
    "ginger-chicken-rice-bowl", "Ginger chicken rice bowl",
    "Fresh ginger and sesame, with no garlic or onion.", .lunch, servings: 3, minutes: 30,
    for: "ibs bodybuilding endurance pregnancy",
    [
      .init(.chickenBreast, 400, 14, "oz"),
      .init(.whiteRice, 185, 1, "cup"),
      .init(.bokChoy, 210, 3, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.ginger, 12, 2, "tbsp"),
      .init(.tamari, 18, 1, "tbsp"),
      .init(.canolaOil, 13.5, 1, "tbsp"),
      .init(.sesameOil, 4.5, 1, "tsp"),
      .init(.scallionTops, 18, 3, "tbsp"),
    ],
    steps: [
      "Cook the rice in 2 cups of water, covered, for 15 to 18 minutes.",
      "Slice the chicken thinly. Stir-fry it in the canola oil over high heat until it reaches 165°F (74°C), about 6 minutes. Set aside.",
      "Stir-fry the sliced carrot, bok choy and ginger for 4 minutes with a splash of water.",
      "Return the chicken, add the tamari and sesame oil, and serve over the rice with the scallion tops.",
    ],
    tips: [
      "ibs": "Use only the green part of the scallions: the white part is high-FODMAP.",
      "celiac": "Ordinary soy sauce contains wheat. Use tamari labeled gluten-free.",
      "endurance": "Have a double portion of rice on heavy training days.",
    ])

  private static let turkeyRiceSoup = HomeRecipe(
    "turkey-rice-zucchini-soup", "Turkey, rice and zucchini soup",
    "Tender vegetables and small pieces of turkey in a clear soup.", .lunch, servings: 3, minutes: 35,
    for: "eoe ibd ibs liver hypothyroid hypertension heart_disease",
    [
      .init(.groundTurkey, 280, 10, "oz"),
      .init(.whiteRice, 93, 0.5, "cup"),
      .init(.zucchini, 186, 1.5, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
      .init(.salt, 1.5, 0.25, "tsp"),
    ],
    steps: [
      "Brown the turkey in the oil, breaking it into small pieces, until it reaches 165°F (74°C).",
      "Add 6 cups of water, the thyme, salt, rice and finely diced carrot. Simmer for 15 minutes.",
      "Peel and dice the zucchini, add it and cook for 10 minutes, until everything is very soft.",
      "Stir in the finely chopped parsley.",
    ],
    tips: [
      "ibd": "Peel the zucchini and cook everything until soft. Blend it during a flare or with a stricture.",
      "eoe": "Soup keeps the meat moist, so it is less likely to get stuck.",
      "ibs": "Don't swap in store-bought broth: most has onion and garlic.",
    ])

  private static let cabbageChickenRice = HomeRecipe(
    "cabbage-chicken-rice", "Stir-fried cabbage and chicken rice",
    "Crisp-tender cabbage with a small portion of chicken, and no soy sauce.", .lunch, servings: 3, minutes: 25,
    for: "ckd hypertension heart_disease high_cholesterol",
    [
      .init(.chickenBreast, 170, 6, "oz"),
      .init(.whiteRice, 139, 0.75, "cup"),
      .init(.cabbage, 267, 3, "cup"),
      .init(.carrot, 64, 0.5, "cup"),
      .init(.garlic, 6, 2, "clove"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.canolaOil, 20, 1.5, "tbsp"),
      .init(.sesameOil, 9, 2, "tsp"),
      .init(.ciderVinegar, 30, 2, "tbsp"),
    ],
    steps: [
      "Cook the rice in 1 1/2 cups of water, covered, for 15 to 18 minutes.",
      "Slice the chicken thinly and stir-fry it in half the canola oil until it reaches 165°F (74°C). Set aside.",
      "Stir-fry the shredded cabbage and carrot in the rest of the canola oil for 4 minutes, then add the garlic and ginger for 1 minute.",
      "Return the chicken and finish with the vinegar and sesame oil. Serve over the rice.",
    ],
    tips: [
      "ckd": "The chicken portion is small on purpose. On dialysis you may need more: ask your dietitian.",
      "hypertension": "Vinegar and ginger do the work of soy sauce, which has about 900 mg of sodium a tablespoon.",
    ])

  private static let cauliflowerSoup = HomeRecipe(
    "roasted-cauliflower-soup", "Roasted cauliflower soup",
    "Silky without cream, and light enough to go with something else.", .lunch, servings: 3, minutes: 45,
    for: "ckd weight_loss hypertension heart_disease high_cholesterol eoe",
    [
      .init(.cauliflower, 428, 4, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 6, 2, "clove"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Heat the oven to 425°F (220°C). Toss the cauliflower, onion and whole garlic cloves with the oil and thyme.",
      "Roast for 25 to 30 minutes, until golden at the edges.",
      "Simmer with 3 cups of water for 8 minutes, then blend until completely smooth.",
      "Season with the salt and lemon juice.",
    ],
    tips: [
      "ckd": "Goes well with white bread or rice. If fluids are limited, count the soup.",
      "weight_loss": "Low in calories but also in protein, so add grilled chicken or fish on the side.",
      "eoe": "Blend it fully smooth.",
    ])

  private static let eggPita = HomeRecipe(
    "egg-dill-pita", "Dill egg salad pita",
    "Greek yogurt takes the place of mayonnaise.", .lunch, servings: 2, minutes: 20,
    for: "hypothyroid weight_loss pregnancy t2_diabetes t1_diabetes",
    [
      .init(.egg, 200, 4, "large"),
      .init(.greekYogurt, 61, 0.25, "cup"),
      .init(.cucumber, 104, 1, "cup"),
      .init(.romaine, 47, 1, "cup"),
      .init(.dill, 4, 0.5, "cup"),
      .init(.mustard, 5, 1, "tsp"),
      .init(.wholeWheatPita, 64, 1, "large"),
    ],
    steps: [
      "Cover the eggs with cold water, bring to a boil, then cook for 10 to 12 minutes, until the yolks are firm.",
      "Cool them in cold water, peel and chop.",
      "Mix with the yogurt, mustard and chopped dill.",
      "Halve the pita and fill it with the lettuce, cucumber and egg salad.",
    ],
    tips: [
      "hypothyroid": "Eggs and yogurt both bring iodine. Calcium blocks thyroid tablets, so keep dairy 4 hours from your dose.",
      "pregnancy": "Keep it cold and eat it within a day. Rinse the lettuce even if the bag says washed.",
    ])

  private static let blackBeanBowl = HomeRecipe(
    "black-bean-sweet-potato-bowl", "Black bean and sweet potato bowl",
    "Roasted sweet potato, lime and cumin over crisp lettuce.", .lunch, servings: 2, minutes: 35,
    for: "hypertension heart_disease high_cholesterol endurance pregnancy",
    [
      .init(.sweetPotato, 300, 2.25, "cup"),
      .init(.blackBeans, 258, 1.5, "cup"),
      .init(.avocado, 75, 0.5, "medium"),
      .init(.romaine, 94, 2, "cup"),
      .init(.cilantro, 8, 0.5, "cup"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.cumin, 2.1, 1, "tsp"),
      .init(.paprika, 2.3, 1, "tsp"),
    ],
    steps: [
      "Heat the oven to 425°F (220°C). Toss cubed sweet potato with the oil, cumin and paprika and roast for 25 minutes.",
      "Warm the beans.",
      "Pile the lettuce, beans and sweet potato into bowls. Top with the avocado, cilantro and lime juice.",
    ],
    tips: [
      "hypertension": "Rich in potassium, which helps lower blood pressure. Not for you if you also have kidney disease.",
      "endurance": "High in fiber, so have it after training rather than right before.",
      "pregnancy": "Beans are a good source of folate and iron. Wash the lettuce and herbs well.",
    ])

  private static let shrimpAvocado = HomeRecipe(
    "lime-shrimp-avocado-salad", "Lime shrimp and avocado salad",
    "Quick pan-cooked shrimp over a crunchy salad.", .lunch, servings: 2, minutes: 15,
    for: "t2_diabetes t1_diabetes weight_loss hypothyroid liver bodybuilding pregnancy hypertension heart_disease high_cholesterol",
    mediterranean: true,
    [
      .init(.shrimp, 284, 10, "oz"),
      .init(.avocado, 100, 0.667, "medium"),
      .init(.romaine, 141, 3, "cup"),
      .init(.cucumber, 104, 1, "cup"),
      .init(.tomato, 123, 1, "medium"),
      .init(.cilantro, 8, 0.5, "cup"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.paprika, 1.2, 0.5, "tsp"),
    ],
    steps: [
      "Toss the shrimp with the paprika and half the oil.",
      "Cook in a hot pan for about 2 minutes a side, until pink and firm all through (145°F / 63°C).",
      "Toss the chopped vegetables with the lime juice and the rest of the oil. Top with the avocado, shrimp and cilantro.",
    ],
    tips: [
      "liver": "Never eat raw or undercooked shellfish with liver disease: cook shrimp until solid and pink throughout.",
      "pregnancy": "Shrimp is low in mercury. Make sure it is cooked through.",
      "hypertension": "Check the bag: many frozen shrimp are packed in salty water.",
    ])

  private static let salmonPotato = HomeRecipe(
    "salmon-green-bean-potato-salad", "Salmon, potato and green bean salad",
    "Warm potatoes soak up a lemon and dill dressing.", .lunch, servings: 2, minutes: 30,
    for: "ibs hypothyroid pregnancy liver hypertension heart_disease high_cholesterol", mediterranean: true,
    [
      .init(.cannedSalmon, 200, 7, "oz"),
      .init(.potato, 340, 2, "medium"),
      .init(.greenBeans, 150, 1.5, "cup"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.dill, 4, 0.5, "cup"),
      .init(.chives, 6, 2, "tbsp"),
      .init(.mustard, 5, 1, "tsp"),
    ],
    steps: [
      "Boil the potatoes in chunks for 12 minutes. Add the green beans for the last 4 minutes, then drain.",
      "Whisk the oil, lemon juice, mustard and herbs.",
      "Toss the warm vegetables in the dressing and flake the salmon over the top.",
    ],
    tips: [
      "pregnancy": "Canned salmon is already cooked and low in mercury. The soft bones are a good source of calcium.",
      "ibs": "Chives replace the usual shallot.",
      "hypothyroid": "Fish brings iodine and selenium.",
    ])

  private static let tofuPeanutBowl = HomeRecipe(
    "peanut-tofu-rice-noodles", "Peanut tofu rice noodles (gluten-free)",
    "Cool noodles, crisp tofu and a lime and peanut sauce.", .lunch, servings: 3, minutes: 25,
    for: "ibs endurance bodybuilding",
    [
      .init(.tofu, 396, 1, "block"),
      .init(.riceNoodles, 170, 6, "oz"),
      .init(.peanutButter, 48, 3, "tbsp"),
      .init(.carrot, 128, 1, "cup"),
      .init(.cucumber, 156, 1.5, "cup"),
      .init(.tamari, 12, 2, "tsp"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.scallionTops, 18, 3, "tbsp"),
    ],
    steps: [
      "Soak or cook the noodles as the packet says, then rinse in cold water and drain.",
      "Press and cube the tofu. Fry it in the oil for 8 minutes, turning, until golden.",
      "Whisk the peanut butter, tamari, lime juice, ginger and 3 tbsp of hot water.",
      "Toss the noodles with the grated carrot, cucumber, tofu and sauce. Top with the scallion tops.",
    ],
    tips: [
      "ibs": "Pick peanut butter without honey or high-fructose corn syrup.",
      "celiac": "Check that the noodles and tamari are labeled gluten-free.",
      "bodybuilding": "Use extra tofu for more protein: another 100 g adds about 10 g.",
    ])

  private static let chickenButternut = HomeRecipe(
    "chicken-butternut-quinoa", "Chicken, butternut and quinoa bowl",
    "Roasted on one tray and made without the six common EoE triggers.", .lunch, servings: 3, minutes: 40,
    for: "eoe pregnancy hypertension heart_disease high_cholesterol bodybuilding endurance hypothyroid", mediterranean: true,
    [
      .init(.chickenThigh, 400, 14, "oz"),
      .init(.butternut, 420, 3, "cup"),
      .init(.quinoa, 128, 0.75, "cup"),
      .init(.spinach, 90, 3, "cup"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.paprika, 2.3, 1, "tsp"),
      .init(.oregano, 1, 1, "tsp"),
    ],
    steps: [
      "Heat the oven to 425°F (220°C). Toss the chicken and cubed squash with the oil, paprika and oregano on a tray.",
      "Roast for 25 minutes, until the chicken reaches 165°F (74°C) and the squash is soft.",
      "Simmer the quinoa in 1 1/2 cups of water for 15 minutes. Stir in the spinach to wilt it.",
      "Slice the chicken, serve over the quinoa with the squash and add the lemon juice.",
    ],
    tips: [
      "eoe": "Thigh stays moister than breast. Cut it small and spoon the juices over it.",
      "endurance": "Good the evening before a long day.",
    ])

  private static let whiteBeanKale = HomeRecipe(
    "white-bean-kale-soup", "White bean and kale soup",
    "A Tuscan-style pot with plenty of fiber.", .lunch, servings: 4, minutes: 35,
    for: "hypertension heart_disease high_cholesterol weight_loss pregnancy t2_diabetes t1_diabetes", mediterranean: true,
    [
      .init(.whiteBeans, 443, 2.5, "cup"),
      .init(.kale, 84, 4, "cup"),
      .init(.cannedTomatoes, 240, 1, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.celery, 101, 1, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 9, 3, "clove"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.oregano, 2, 2, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
    ],
    steps: [
      "Soften the chopped onion, carrot and celery in the oil for 8 minutes. Add the garlic and oregano for 1 minute.",
      "Add the tomatoes, beans and 4 cups of water. Simmer for 15 minutes.",
      "Mash a few beans against the pot to thicken it. Add the kale and cook for 5 minutes.",
      "Finish with the lemon juice.",
    ],
    tips: [
      "high_cholesterol": "Beans and vegetables bring soluble fiber, with almost no saturated fat.",
      "weight_loss": "Filling for its calories. Freeze single portions for busy days.",
    ])
}
