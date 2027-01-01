extension RecipeLibrary {
  static let dinners: [HomeRecipe] = [
    salmonBroccoli, codPotato, lemonChickenRice, softMeatballs, beefBroccoli, turkeyChili, chickpeaCurry, lentilEggplant,
    chickenPasta, porkQuinoa, fishTacos, sesameTofu, chickenCongee, garlicShrimp, mushroomBarley, salmonButternut, shrimpRice,
  ]

  private static let salmonBroccoli = HomeRecipe(
    "lemon-salmon-broccoli-rice", "Lemon salmon with broccoli and brown rice",
    "A simple tray of fish and vegetables, rich in omega-3.", .dinner, servings: 2, minutes: 35,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes pregnancy hypothyroid", mediterranean: true,
    [
      .init(.salmon, 220, 8, "oz"),
      .init(.broccoli, 228, 2.5, "cup"),
      .init(.brownRice, 62, 0.333, "cup"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.dill, 4, 0.5, "cup"),
      .init(.garlic, 3, 1, "clove"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Simmer the rice in 1 cup of water, covered, for about 30 minutes.",
      "Heat the oven to 400°F (200°C). Put the salmon on a lined tray with the pepper, grated garlic and half the lemon juice.",
      "Bake for 12 to 15 minutes, until it flakes and reaches 145°F (63°C).",
      "Steam the broccoli for 4 minutes. Serve with the rice, dill and the rest of the lemon juice.",
    ],
    tips: [
      "heart_disease": "Fatty fish twice a week is a good target. The salmon brings its own oil, so none is added.",
      "pregnancy": "Salmon is low in mercury. Cook it until it is opaque all the way through.",
      "t2_diabetes": "The rice portion is small. Fill up on the broccoli.",
    ])

  private static let codPotato = HomeRecipe(
    "herb-cod-potatoes", "Herb-baked cod with potatoes and green beans",
    "Mild white fish with parsley, lemon and crisp potatoes.", .dinner, servings: 2, minutes: 45,
    for: "ibs liver hypothyroid pregnancy hypertension heart_disease high_cholesterol weight_loss t2_diabetes t1_diabetes",
    mediterranean: true,
    [
      .init(.cod, 300, 2, "fillet"),
      .init(.potato, 340, 2, "medium"),
      .init(.greenBeans, 150, 1.5, "cup"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.parsley, 15, 0.25, "cup"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Heat the oven to 425°F (220°C). Slice the potatoes thinly, toss with half the oil and the thyme, and roast for 20 minutes.",
      "Add the green beans and the cod to the tray. Top with the parsley, salt, lemon juice and the rest of the oil.",
      "Bake for 12 to 15 minutes, until the fish flakes and reaches 145°F (63°C).",
    ],
    tips: [
      "hypothyroid": "Cod is one of the best food sources of iodine.",
      "liver": "Lean protein with little sodium. Leave out the salt if you retain fluid.",
      "ibs": "The herbs give flavor without garlic or onion.",
    ])

  private static let lemonChickenRice = HomeRecipe(
    "lemon-thyme-chicken-rice", "Lemon thyme chicken with rice and green beans",
    "A kidney-friendly plate: small protein, white rice and a low-potassium vegetable.", .dinner, servings: 3, minutes: 35,
    for: "ckd eoe ibs hypertension heart_disease high_cholesterol",
    [
      .init(.chickenBreast, 227, 8, "oz"),
      .init(.whiteRice, 139, 0.75, "cup"),
      .init(.greenBeans, 200, 2, "cup"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Cook the rice in 1 1/2 cups of water, covered, for 15 to 18 minutes.",
      "Rub the chicken with the thyme, pepper and 1 tbsp of the oil. Pan-fry for 5 to 6 minutes a side, until it reaches 165°F (74°C).",
      "Boil the green beans for 5 minutes, until soft, and drain them well.",
      "Slice the chicken thinly. Serve with the rice, beans, lemon juice and the rest of the oil.",
    ],
    tips: [
      "ckd": "Boiling and draining the beans removes some of their potassium. Ask your dietitian how much protein you need.",
      "eoe": "Slice the chicken thinly across the grain and keep it moist with the lemon and oil.",
    ])

  private static let softMeatballs = HomeRecipe(
    "soft-turkey-meatballs-mash", "Soft turkey meatballs with carrot mash",
    "Tender meatballs simmered, not fried, over smooth potato and carrot.", .dinner, servings: 4, minutes: 45,
    for: "ibd eoe ibs liver hypothyroid pregnancy hypertension heart_disease",
    [
      .init(.groundTurkey, 454, 1, "lb"),
      .init(.riceFlour, 40, 0.25, "cup"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.potato, 425, 2.5, "medium"),
      .init(.carrot, 192, 1.5, "cup"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
      .init(.salt, 1.5, 0.25, "tsp"),
    ],
    steps: [
      "Peel the potatoes, carrots and zucchini. Boil the potatoes and carrots for 20 minutes, until very soft.",
      "Finely grate the zucchini. Mix with the turkey, rice flour, parsley and half the salt, and shape into 16 small balls.",
      "Simmer the meatballs gently in water for 10 to 12 minutes, until the centers reach 165°F (74°C).",
      "Mash the vegetables with the oil, the rest of the salt and a little cooking water. Serve the meatballs on top.",
    ],
    tips: [
      "ibd": "Peeled, soft vegetables suit a flare. Leave out the parsley if you have a stricture.",
      "eoe": "No egg or breadcrumbs: rice flour holds the meatballs together.",
      "liver": "Leave out the salt if you retain fluid.",
    ])

  private static let beefBroccoli = HomeRecipe(
    "beef-broccoli-stir-fry", "Beef and broccoli with brown rice",
    "Lean sirloin and twice as much broccoli, in a light ginger sauce.", .dinner, servings: 3, minutes: 35,
    for: "bodybuilding endurance pregnancy",
    [
      .init(.sirloin, 400, 14, "oz"),
      .init(.broccoli, 364, 4, "cup"),
      .init(.brownRice, 185, 1, "cup"),
      .init(.tamari, 18, 1, "tbsp"),
      .init(.garlic, 6, 2, "clove"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.cornstarch, 8, 1, "tbsp"),
      .init(.canolaOil, 13.5, 1, "tbsp"),
    ],
    steps: [
      "Simmer the rice in 2 1/4 cups of water, covered, for about 30 minutes.",
      "Slice the beef thinly and toss it with the cornstarch.",
      "Stir-fry the beef in the oil over high heat until browned with no pink left (at least 145°F / 63°C; 160°F / 71°C in pregnancy). Set aside.",
      "Stir-fry the broccoli with 1/4 cup of water for 4 minutes. Add the garlic, ginger, tamari and beef for 1 minute.",
    ],
    tips: [
      "pregnancy": "A good source of iron. Cook the beef until no pink is left.",
      "bodybuilding": "Spread protein through the day: this gives one full meal's worth.",
      "celiac": "Use tamari labeled gluten-free: ordinary soy sauce contains wheat.",
    ])

  private static let turkeyChili = HomeRecipe(
    "turkey-white-bean-chili", "Turkey and white bean chili",
    "A lighter chili with warm spices and no added salt.", .dinner, servings: 4, minutes: 40,
    for: "weight_loss bodybuilding hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes hypothyroid liver",
    [
      .init(.groundTurkey, 340, 12, "oz"),
      .init(.whiteBeans, 354, 2, "cup"),
      .init(.cannedTomatoes, 360, 1.5, "cup"),
      .init(.greenPepper, 149, 1, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 9, 3, "clove"),
      .init(.cumin, 4.2, 2, "tsp"),
      .init(.paprika, 4.6, 2, "tsp"),
      .init(.oregano, 1, 1, "tsp"),
      .init(.canolaOil, 9, 2, "tsp"),
    ],
    steps: [
      "Brown the turkey in the oil, breaking it up, until it reaches 165°F (74°C).",
      "Add the chopped onion and pepper for 5 minutes, then the garlic and spices for 1 minute.",
      "Add the tomatoes, beans and 1 cup of water. Simmer for 20 minutes, until thick.",
    ],
    tips: [
      "weight_loss": "High in protein and fiber, so it keeps you full. Serve it over greens.",
      "t1_diabetes": "The bean carbs are absorbed slowly: watch for a later rise.",
      "hypertension": "Chili powder mixes often contain salt, so this uses single spices.",
    ])

  private static let chickpeaCurry = HomeRecipe(
    "chickpea-spinach-curry", "Chickpea and spinach curry with rice",
    "A vegan weeknight curry in a tomato and ginger sauce.", .dinner, servings: 4, minutes: 35,
    for: "hypertension heart_disease high_cholesterol pregnancy endurance",
    [
      .init(.chickpeas, 410, 2.5, "cup"),
      .init(.spinach, 180, 6, "cup"),
      .init(.cannedTomatoes, 360, 1.5, "cup"),
      .init(.whiteRice, 185, 1, "cup"),
      .init(.onion, 160, 1, "cup"),
      .init(.garlic, 9, 3, "clove"),
      .init(.ginger, 12, 2, "tbsp"),
      .init(.curryPowder, 6, 1, "tbsp"),
      .init(.canolaOil, 20, 1.5, "tbsp"),
    ],
    steps: [
      "Cook the rice in 2 cups of water, covered, for 15 to 18 minutes.",
      "Cook the chopped onion in the oil for 8 minutes. Add the garlic, ginger and curry powder for 1 minute.",
      "Add the tomatoes, chickpeas and 1/2 cup of water. Simmer for 15 minutes.",
      "Stir in the spinach until it wilts, and serve over the rice.",
    ],
    tips: [
      "pregnancy": "Chickpeas and spinach are rich in folate, and the tomatoes help you absorb the iron.",
      "hypertension": "Use curry powder with no added salt.",
      "high_cholesterol": "A meat-free dinner once or twice a week cuts saturated fat.",
    ])

  private static let lentilEggplant = HomeRecipe(
    "lentil-eggplant-bake", "Lentil and eggplant bake with feta",
    "Roasted eggplant on a rich tomato and lentil sauce.", .dinner, servings: 4, minutes: 60,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes weight_loss pregnancy", mediterranean: true,
    [
      .init(.lentils, 144, 0.75, "cup"),
      .init(.eggplant, 492, 6, "cup"),
      .init(.cannedTomatoes, 480, 2, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 9, 3, "clove"),
      .init(.feta, 50, 0.333, "cup"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.oregano, 2, 2, "tsp"),
    ],
    steps: [
      "Heat the oven to 425°F (220°C). Toss cubed eggplant with half the oil and roast for 25 minutes.",
      "Boil the lentils in plenty of water for 20 minutes, until tender, and drain.",
      "Cook the chopped onion and garlic in the rest of the oil. Add the tomatoes, oregano and lentils and simmer for 10 minutes.",
      "Spread the sauce in a dish, top with the eggplant and feta, and bake for 10 minutes.",
    ],
    tips: [
      "pregnancy": "Use pasteurized feta and bake until it is hot all the way through.",
      "heart_disease": "A little feta goes a long way: most of the sodium comes from it.",
      "celiac": "Pick over and rinse the lentils: stray wheat or barley grains turn up in them.",
    ])

  private static let chickenPasta = HomeRecipe(
    "chicken-zucchini-pasta", "Whole-wheat pasta with chicken and zucchini",
    "Carbs and protein together for the evening before a big session.", .dinner, servings: 3, minutes: 30,
    for: "endurance bodybuilding pregnancy", mediterranean: true,
    [
      .init(.wholeWheatPasta, 227, 8, "oz"),
      .init(.chickenBreast, 340, 12, "oz"),
      .init(.zucchini, 248, 2, "cup"),
      .init(.tomato, 246, 2, "medium"),
      .init(.garlic, 6, 2, "clove"),
      .init(.basil, 12, 0.5, "cup"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.salt, 1.5, 0.25, "tsp"),
    ],
    steps: [
      "Boil the pasta in unsalted water until tender. Keep 1/2 cup of the water.",
      "Dice the chicken and cook it in half the oil until it reaches 165°F (74°C). Set aside.",
      "Cook the zucchini and garlic in the rest of the oil for 5 minutes. Add the chopped tomatoes and salt for 3 minutes.",
      "Toss with the pasta, chicken, basil and a little of the pasta water.",
    ],
    tips: [
      "endurance": "Use white pasta the night before a race if fiber upsets your stomach.",
      "bodybuilding": "Leftovers make a good lunch after training.",
    ])

  private static let porkQuinoa = HomeRecipe(
    "pork-apple-cabbage-quinoa", "Pork tenderloin with apple and cabbage",
    "Lean pork with sweet, soft cabbage over quinoa.", .dinner, servings: 4, minutes: 40,
    for: "t2_diabetes t1_diabetes weight_loss hypothyroid liver hypertension heart_disease high_cholesterol pregnancy bodybuilding",
    [
      .init(.porkTenderloin, 454, 1, "lb"),
      .init(.cabbage, 356, 4, "cup"),
      .init(.apple, 182, 1, "medium"),
      .init(.quinoa, 85, 0.5, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.ciderVinegar, 30, 2, "tbsp"),
      .init(.canolaOil, 20, 1.5, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
    ],
    steps: [
      "Heat the oven to 400°F (200°C). Rub the pork with the thyme and brown it in half the oil for 5 minutes.",
      "Roast for 15 to 18 minutes, until the center reaches 145°F (63°C). Rest it for at least 3 minutes before slicing.",
      "Simmer the quinoa in 1 cup of water for 15 minutes.",
      "Cook the sliced onion, cabbage and apple in the rest of the oil for 12 minutes. Stir in the vinegar.",
    ],
    tips: [
      "liver": "Lean meat is a good source of the zinc that liver disease can deplete.",
      "hypothyroid": "Cooked cabbage in normal portions is fine for most people with an underactive thyroid.",
      "pregnancy": "Use a thermometer: pork is safe at 145°F (63°C) after resting.",
    ])

  private static let fishTacos = HomeRecipe(
    "tilapia-lime-slaw-tacos", "Fish tacos with lime slaw",
    "Spiced tilapia in corn tortillas with crunchy cabbage.", .dinner, servings: 3, minutes: 25,
    for: "t2_diabetes t1_diabetes weight_loss hypertension heart_disease high_cholesterol pregnancy",
    [
      .init(.tilapia, 340, 12, "oz"),
      .init(.cornTortillas, 144, 6, "small"),
      .init(.cabbage, 223, 2.5, "cup"),
      .init(.greekYogurt, 82, 0.333, "cup"),
      .init(.cilantro, 8, 0.5, "cup"),
      .init(.limeJuice, 45, 3, "tbsp"),
      .init(.canolaOil, 13.5, 1, "tbsp"),
      .init(.cumin, 2.1, 1, "tsp"),
      .init(.paprika, 2.3, 1, "tsp"),
    ],
    steps: [
      "Shred the cabbage and toss it with the yogurt, cilantro and 2 tbsp of the lime juice.",
      "Rub the fish with the cumin and paprika. Pan-fry it in the oil for 3 minutes a side, until it flakes and reaches 145°F (63°C).",
      "Warm the tortillas in a dry pan. Fill them with the fish and slaw and add the rest of the lime juice.",
    ],
    tips: [
      "celiac": "Check that the tortillas are labeled gluten-free, and warm them in a clean pan.",
      "pregnancy": "Tilapia is low in mercury. Use pasteurized yogurt.",
      "t2_diabetes": "Two small corn tortillas have about 20 g of carbs.",
    ])

  private static let sesameTofu = HomeRecipe(
    "sesame-tofu-green-beans", "Sesame tofu and green beans",
    "A low-carb vegan stir-fry with plenty of crunch.", .dinner, servings: 2, minutes: 25,
    for: "t2_diabetes t1_diabetes weight_loss bodybuilding high_cholesterol hypertension heart_disease",
    [
      .init(.tofu, 396, 1, "block"),
      .init(.greenBeans, 250, 2.5, "cup"),
      .init(.redPepper, 149, 1, "cup"),
      .init(.garlic, 6, 2, "clove"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.tamari, 12, 2, "tsp"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.sesameSeeds, 9, 1, "tbsp"),
    ],
    steps: [
      "Press the tofu for 10 minutes and cut it into cubes.",
      "Fry the tofu in the oil for 8 minutes, turning, until golden. Set aside.",
      "Stir-fry the green beans and pepper with a splash of water for 5 minutes. Add the garlic and ginger for 1 minute.",
      "Return the tofu with the tamari and scatter with the sesame seeds.",
    ],
    tips: [
      "hypertension": "Nearly all the sodium is in the tamari. Use half and add lime juice.",
      "t1_diabetes": "Low in carbs: add a measured portion of rice if you need more.",
      "celiac": "Use tamari labeled gluten-free.",
    ])

  private static let chickenCongee = HomeRecipe(
    "gentle-chicken-congee", "Gentle chicken and rice congee",
    "Slow-cooked rice with shredded chicken and ginger for low-appetite days.", .dinner, servings: 3, minutes: 60,
    for: "ibd eoe ckd ibs hypertension heart_disease",
    [
      .init(.chickenThigh, 250, 9, "oz"),
      .init(.whiteRice, 139, 0.75, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.ginger, 12, 2, "tbsp"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.chives, 6, 2, "tbsp"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Simmer the chicken, rice, finely diced carrot and ginger in 7 cups of water for 30 minutes, stirring often.",
      "Lift out the chicken and check it has reached 165°F (74°C). Shred it finely.",
      "Cook the rice for 15 to 20 minutes more, until it is thick and very soft.",
      "Return the chicken and stir in the oil and salt. Top with finely cut chives.",
    ],
    tips: [
      "ibd": "Soft and low in fiber for a flare. Leave out the chives if you have a stricture.",
      "ckd": "If fluids are limited, count the cooking water. On dialysis you may need more chicken.",
      "eoe": "Shred the chicken finely so that nothing is dry or chewy.",
    ])

  private static let garlicShrimp = HomeRecipe(
    "garlic-shrimp-zucchini", "Garlic shrimp with zucchini ribbons",
    "All the flavor of scampi without the pasta or wine.", .dinner, servings: 2, minutes: 20,
    for: "t2_diabetes t1_diabetes weight_loss hypothyroid liver hypertension heart_disease high_cholesterol bodybuilding pregnancy",
    mediterranean: true,
    [
      .init(.shrimp, 340, 12, "oz"),
      .init(.zucchini, 496, 4, "cup"),
      .init(.tomato, 123, 1, "medium"),
      .init(.garlic, 12, 4, "clove"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.parsley, 15, 0.25, "cup"),
    ],
    steps: [
      "Cut the zucchini into ribbons with a vegetable peeler.",
      "Warm the garlic in the oil for 1 minute. Add the shrimp and cook for 2 minutes a side, until pink and firm (145°F / 63°C).",
      "Lift out the shrimp. Cook the zucchini and chopped tomato for 3 minutes.",
      "Return the shrimp with the lemon juice and parsley.",
    ],
    tips: [
      "liver": "Cook the shrimp until solid and pink throughout: raw shellfish is dangerous with liver disease.",
      "hypothyroid": "Shrimp brings both iodine and selenium.",
      "t1_diabetes": "Low in carbs, so add a measured portion of bread or rice if you need it.",
    ])

  private static let mushroomBarley = HomeRecipe(
    "mushroom-barley-pot", "Mushroom and barley pot",
    "Cooked like a risotto, with barley for soluble fiber.", .dinner, servings: 4, minutes: 55,
    for: "high_cholesterol hypertension heart_disease",
    [
      .init(.barley, 200, 1, "cup"),
      .init(.mushrooms, 350, 5, "cup"),
      .init(.spinach, 90, 3, "cup"),
      .init(.onion, 80, 0.5, "cup"),
      .init(.garlic, 9, 3, "clove"),
      .init(.whiteBeans, 177, 1, "cup"),
      .init(.oliveOil, 27, 2, "tbsp"),
      .init(.thyme, 2, 2, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
    ],
    steps: [
      "Brown the sliced mushrooms in half the oil for 8 minutes. Set aside.",
      "Soften the chopped onion and garlic in the rest of the oil. Stir in the barley and thyme for 2 minutes.",
      "Add 4 cups of hot water and simmer for 35 to 40 minutes, stirring now and then, until tender.",
      "Stir in the beans, mushrooms, spinach and lemon juice until hot.",
    ],
    tips: [
      "high_cholesterol": "Barley, like oats, has beta-glucan, a soluble fiber that helps lower LDL.",
      "celiac": "Barley contains gluten. Use brown rice instead.",
    ])

  private static let salmonButternut = HomeRecipe(
    "salmon-butternut-mash", "Baked salmon with butternut mash",
    "Soft fish and smooth squash, with very little chewing.", .dinner, servings: 2, minutes: 35,
    for: "ibd hypothyroid liver pregnancy", mediterranean: true,
    [
      .init(.salmon, 227, 8, "oz"),
      .init(.butternut, 420, 3, "cup"),
      .init(.whiteRice, 46, 0.25, "cup"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Cook the rice in 2/3 cup of water, covered, for 15 to 18 minutes.",
      "Steam the cubed squash for 15 minutes, until very soft. Mash it with the oil and salt.",
      "Bake the salmon at 400°F (200°C) for 12 to 15 minutes, until it flakes and reaches 145°F (63°C).",
      "Take off the skin. Serve with the rice and mash and add the lemon juice.",
    ],
    tips: [
      "ibd": "Oily fish gives protein and omega-3 in a soft meal. Leave out the salmon skin.",
      "liver": "Leave out the salt if you retain fluid.",
      "pregnancy": "Cook the salmon until it is opaque in the middle.",
    ])

  private static let shrimpRice = HomeRecipe(
    "pineapple-shrimp-rice", "Pineapple shrimp with rice",
    "Sweet, sharp and gingery, with a light portion of shrimp.", .dinner, servings: 3, minutes: 25,
    for: "ckd ibs hypertension heart_disease high_cholesterol",
    [
      .init(.shrimp, 227, 8, "oz"),
      .init(.pineapple, 206, 1.25, "cup"),
      .init(.whiteRice, 139, 0.75, "cup"),
      .init(.cabbage, 178, 2, "cup"),
      .init(.ginger, 6, 1, "tbsp"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.canolaOil, 27, 2, "tbsp"),
      .init(.scallionTops, 12, 2, "tbsp"),
    ],
    steps: [
      "Cook the rice in 1 1/2 cups of water, covered, for 15 to 18 minutes.",
      "Stir-fry the shredded cabbage in half the oil for 3 minutes. Add the pineapple and ginger for 2 minutes and set aside.",
      "Cook the shrimp in the rest of the oil for 2 minutes a side, until pink and firm (145°F / 63°C).",
      "Toss together with the lime juice and serve over the rice with the scallion tops.",
    ],
    tips: [
      "ckd": "Choose shrimp with no added phosphates or salt: words with \"phos\" on the label mean added phosphorus.",
      "ibs": "Use only the green part of the scallions.",
    ])
}
