/// For pairs that few other recipes suit: a sore gut, EoE or a low-FODMAP diet together with diabetes, liver or thyroid
/// disease, pregnancy or training.
extension RecipeLibrary {
  static let severalConditions: [HomeRecipe] = [
    cottageEggBake, turkeyRiceBowl, raspberryChiaOats, turkeyZucchiniPatties, pepperBeanBowl, gingerPorkRice,
    turkeySpinachPolenta, chickpeaEggplant, pumpkinSeedChicken, turkeyMeatballBites, chickenRiceBalls,
  ]

  private static let cottageEggBake = HomeRecipe(
    "spinach-cottage-egg-bake", "Spinach and cottage cheese egg bake",
    "A soft, high-protein bake to cut and reheat.", .breakfast, servings: 2, minutes: 35,
    for: "t2_diabetes t1_diabetes ibd hypertension heart_disease high_cholesterol weight_loss hypothyroid liver bodybuilding pregnancy",
    [
      .init(.egg, 100, 2, "large"),
      .init(.eggWhite, 132, 4, "large"),
      .init(.cottageCheese, 229, 1, "cup"),
      .init(.spinach, 60, 2, "cup"),
      .init(.potato, 170, 1, "medium"),
      .init(.oliveOil, 18, 4, "tsp"),
      .init(.basil, 6, 0.25, "cup"),
    ],
    steps: [
      "Peel and dice the potato and boil it for 12 minutes, until soft. Wilt the spinach in a dry pan and chop it finely.",
      "Beat the eggs, egg whites and cottage cheese. Stir in the vegetables, oil and finely cut basil.",
      "Bake in an oiled dish at 375°F (190°C) for 20 minutes, until firm in the middle with no liquid egg (160°F / 71°C).",
    ],
    tips: [
      "ibd": "Soft and low in fiber. If lactose bothers you, use lactose-free cottage cheese.",
      "pregnancy": "Use pasteurized cottage cheese and cook it until firm.",
      "liver": "A good morning protein after the overnight fast.",
      "hypothyroid": "Calcium blocks thyroid tablets. Keep dairy 4 hours away from your dose.",
    ])

  private static let turkeyRiceBowl = HomeRecipe(
    "soft-turkey-ginger-rice", "Soft turkey and ginger breakfast rice",
    "Savory, mild and filling, without egg, milk or wheat.", .breakfast, servings: 2, minutes: 30,
    for: "eoe ibd ibs bodybuilding endurance pregnancy hypothyroid liver hypertension heart_disease high_cholesterol",
    [
      .init(.groundTurkey, 227, 8, "oz"),
      .init(.whiteRice, 123, 0.667, "cup"),
      .init(.carrot, 61, 1, "medium"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.ginger, 4, 2, "tsp"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.scallionTops, 6, 1, "tbsp"),
    ],
    steps: [
      "Simmer the rice with the finely grated carrot and ginger in 2 1/2 cups of water for 25 minutes, until very soft.",
      "Meanwhile, cook the turkey in the oil, broken up small, with the peeled, grated zucchini for 8 minutes, until it reaches 165°F (74°C).",
      "Stir the turkey into the rice and top with finely cut scallion tops.",
    ],
    tips: [
      "eoe": "Made without all six common trigger foods. Add hot water if it looks dry.",
      "ibd": "Leave out the scallion tops during a flare or with a stricture.",
      "bodybuilding": "Protein and carbs in one bowl, good after a morning session.",
      "liver": "No added salt. Breakfast matters: try not to skip it.",
    ])

  private static let raspberryChiaOats = HomeRecipe(
    "raspberry-chia-oats", "Raspberry and chia oats",
    "Very high in fiber, so the carbs arrive slowly.", .breakfast, servings: 2, minutes: 10,
    for: "t2_diabetes t1_diabetes endurance hypertension heart_disease high_cholesterol weight_loss pregnancy",
    [
      .init(.oats, 70, 0.875, "cup"),
      .init(.chia, 36, 3, "tbsp"),
      .init(.raspberries, 123, 1, "cup"),
      .init(.almondMilk, 262, 1, "cup"),
      .init(.almonds, 24, 3, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Simmer the oats and cinnamon with the almond milk and 1 cup of water for 5 minutes, stirring.",
      "Take off the heat, stir in the chia and half the raspberries, and leave for 5 minutes to thicken.",
      "Top with the rest of the berries and the chopped almonds.",
    ],
    tips: [
      "t1_diabetes": "About a third of the carbs are fiber. Ask your team whether to count net or total carbs.",
      "endurance": "Eat it at least 3 hours before hard training: this much fiber sits in the stomach.",
      "pregnancy": "Fiber and fluid help with constipation. Wash the berries well.",
      "celiac": "Use only oats labeled gluten-free, and ask your care team first.",
    ])

  private static let turkeyZucchiniPatties = HomeRecipe(
    "turkey-patties-soft-vegetables", "Turkey patties with soft potato and carrot",
    "Juicy patties with grated zucchini and a small, smooth mash.", .lunch, servings: 2, minutes: 35,
    for: "t2_diabetes t1_diabetes eoe ibd ibs bodybuilding weight_loss liver hypothyroid pregnancy hypertension heart_disease high_cholesterol",
    [
      .init(.groundTurkey, 227, 8, "oz"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.potato, 255, 1.5, "medium"),
      .init(.carrot, 61, 1, "medium"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
    ],
    steps: [
      "Peel the potatoes and carrot and boil them for 20 minutes, until very soft.",
      "Peel and grate the zucchini and squeeze it dry. Mix with the turkey and finely chopped parsley, and shape into 4 thin patties.",
      "Fry in half the oil for 5 minutes a side, until the centers reach 165°F (74°C).",
      "Mash the vegetables with the rest of the oil and a little cooking water.",
    ],
    tips: [
      "ibd": "Peeled, soft vegetables suit a flare. Leave out the parsley if you have a stricture.",
      "eoe": "Zucchini keeps the patties moist. Made without all six common trigger foods.",
      "t2_diabetes": "The carbs are nearly all from the potato, so keep to this amount.",
    ])

  private static let pepperBeanBowl = HomeRecipe(
    "smoky-black-bean-pepper-bowl", "Smoky black bean and pepper bowl",
    "Beans, charred peppers and avocado with lime and paprika.", .lunch, servings: 2, minutes: 20,
    for: "t2_diabetes t1_diabetes endurance hypertension heart_disease high_cholesterol weight_loss pregnancy hypothyroid liver",
    [
      .init(.blackBeans, 301, 1.75, "cup"),
      .init(.redPepper, 149, 1, "cup"),
      .init(.tomato, 123, 1, "medium"),
      .init(.avocado, 75, 0.5, "medium"),
      .init(.oliveOil, 13.5, 1, "tbsp"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.paprika, 2.4, 1, "tsp"),
      .init(.cilantro, 8, 0.5, "cup"),
    ],
    steps: [
      "Char the sliced pepper in the oil over high heat for 5 minutes.",
      "Add the drained beans and paprika with a splash of water and warm through for 5 minutes.",
      "Spoon into bowls. Top with the diced tomato, avocado, lime juice and chopped cilantro.",
    ],
    tips: [
      "t2_diabetes": "Beans raise blood sugar more slowly than rice or bread.",
      "endurance": "Plenty of carbs, but also of fiber: better after training than just before.",
      "liver": "Beans are a well-tolerated protein. Use ones with no salt added.",
      "pregnancy": "Beans are a good source of folate. Wash the avocado and cilantro well.",
    ])

  private static let gingerPorkRice = HomeRecipe(
    "soft-ginger-pork-rice", "Soft ginger pork and rice",
    "Thin slices of pork with tender carrots in a light broth.", .dinner, servings: 3, minutes: 35,
    for: "eoe ibd ibs bodybuilding endurance weight_loss pregnancy liver hypothyroid hypertension heart_disease high_cholesterol",
    [
      .init(.porkTenderloin, 340, 0.75, "lb"),
      .init(.whiteRice, 164, 0.9, "cup"),
      .init(.carrot, 128, 1, "cup"),
      .init(.spinach, 90, 3, "cup"),
      .init(.ginger, 12, 2, "tbsp"),
      .init(.canolaOil, 20, 1.5, "tbsp"),
      .init(.scallionTops, 12, 2, "tbsp"),
    ],
    steps: [
      "Cook the rice in 2 cups of water, covered, for 20 minutes, until soft.",
      "Slice the pork very thinly across the grain. Brown it in the oil with the ginger for 3 minutes.",
      "Add the finely diced carrots and 1 cup of water. Cover and simmer for 12 minutes, until the carrots are soft and the pork has reached 145°F (63°C).",
      "Stir in the spinach until wilted. Serve over the rice with finely cut scallion tops.",
    ],
    tips: [
      "eoe": "Thin slices in broth are easier to swallow. Made without all six common trigger foods.",
      "ibd": "Leave out the scallion tops during a flare or with a stricture.",
      "liver": "Lean protein without added salt.",
      "endurance": "Add more rice the evening before a long session.",
    ])

  private static let turkeySpinachPolenta = HomeRecipe(
    "turkey-spinach-polenta", "Turkey and spinach ragu on soft polenta",
    "A mild, slow-simmered sauce without tomato, onion or garlic.", .dinner, servings: 3, minutes: 35,
    for: "t2_diabetes t1_diabetes eoe ibd ibs bodybuilding weight_loss liver hypothyroid pregnancy hypertension heart_disease high_cholesterol",
    [
      .init(.groundTurkey, 340, 12, "oz"),
      .init(.cornmeal, 80, 0.5, "cup"),
      .init(.spinach, 120, 4, "cup"),
      .init(.carrot, 61, 1, "medium"),
      .init(.oliveOil, 20, 1.5, "tbsp"),
      .init(.oregano, 1, 1, "tsp"),
      .init(.basil, 6, 0.25, "cup"),
    ],
    steps: [
      "Brown the turkey in the oil with the finely grated carrot and oregano, breaking it up small.",
      "Add 1 cup of water and simmer for 15 minutes, until soft and the turkey reaches 165°F (74°C). Stir in the finely chopped spinach until wilted.",
      "Whisk the cornmeal into 2 1/2 cups of cold water and simmer for 10 minutes, whisking, until smooth and thick.",
      "Spoon the ragu over the polenta and finish with finely cut basil.",
    ],
    tips: [
      "ibd": "Choose fine cornmeal and cook it until smooth.",
      "eoe": "Made without all six common trigger foods.",
      "celiac": "Corn has no gluten, but check that the cornmeal is labeled gluten-free.",
      "t1_diabetes": "The carbs are nearly all in the polenta, so weigh that part if you dose by carbs.",
    ])

  private static let chickpeaEggplant = HomeRecipe(
    "chickpea-eggplant-stew", "Chickpea and eggplant stew",
    "Smoky, tomato-rich and even better the next day.", .dinner, servings: 3, minutes: 45,
    for: "t2_diabetes t1_diabetes endurance hypertension heart_disease high_cholesterol weight_loss pregnancy hypothyroid liver",
    mediterranean: true,
    [
      .init(.chickpeas, 328, 2, "cup"),
      .init(.eggplant, 410, 5, "cup"),
      .init(.cannedTomatoes, 360, 1.5, "cup"),
      .init(.oliveOil, 34, 2.5, "tbsp"),
      .init(.garlic, 6, 2, "clove"),
      .init(.cumin, 2, 1, "tsp"),
      .init(.paprika, 2.4, 1, "tsp"),
      .init(.parsley, 15, 0.25, "cup"),
    ],
    steps: [
      "Brown the cubed eggplant in the oil for 8 minutes. Add the sliced garlic, cumin and paprika for a minute.",
      "Add the tomatoes, drained chickpeas and 1/2 cup of water. Cover and simmer for 25 minutes, until the eggplant is very tender.",
      "Stir in the chopped parsley. Keeps for 3 days in the fridge.",
    ],
    tips: [
      "t2_diabetes": "High in fiber and eaten without rice or bread, so the carbs stay moderate.",
      "high_cholesterol": "Chickpeas are a good source of soluble fiber.",
      "liver": "Canned tomatoes and chickpeas can be very salty: look for \"no salt added\".",
    ])

  private static let pumpkinSeedChicken = HomeRecipe(
    "pumpkin-seed-pesto-chicken", "Chicken with pumpkin seed pesto",
    "A green sauce without nuts, cheese or garlic over juicy chicken and green beans.", .dinner, servings: 2, minutes: 25,
    for: "t2_diabetes t1_diabetes eoe ibs bodybuilding weight_loss liver hypothyroid pregnancy",
    [
      .init(.chickenBreast, 255, 9, "oz"),
      .init(.greenBeans, 100, 1, "cup"),
      .init(.pumpkinSeeds, 24, 3, "tbsp"),
      .init(.basil, 24, 1, "cup"),
      .init(.oliveOil, 36, 8, "tsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
    ],
    steps: [
      "Boil the green beans for 6 minutes, until tender, and drain them.",
      "Blend the pumpkin seeds, basil, lemon juice and three quarters of the oil with 2 tbsp of water until smooth.",
      "Slice the chicken thinly and fry in the rest of the oil for 6 to 8 minutes, until it reaches 165°F (74°C).",
      "Toss the chicken and beans in the pesto.",
    ],
    tips: [
      "eoe": "Made without all six common trigger foods. Blend the sauce until smooth and cut the chicken small.",
      "t1_diabetes": "Hardly any carbs, so you may need to add a measured serving of rice or fruit.",
      "ibs": "Keep to this amount of pumpkin seeds a serving.",
    ])

  private static let turkeyMeatballBites = HomeRecipe(
    "turkey-zucchini-meatball-bites", "Soft turkey and zucchini bites",
    "Small, tender meatballs to keep in the fridge.", .snack, servings: 3, minutes: 25,
    for: "t2_diabetes t1_diabetes eoe ibd ibs bodybuilding weight_loss liver hypothyroid pregnancy hypertension heart_disease high_cholesterol",
    [
      .init(.groundTurkey, 227, 8, "oz"),
      .init(.zucchini, 93, 0.75, "cup"),
      .init(.riceFlour, 20, 0.125, "cup"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.chives, 6, 2, "tbsp"),
    ],
    steps: [
      "Peel and finely grate the zucchini. Mix with the turkey, rice flour and finely cut chives, and roll into 12 balls.",
      "Brown in the oil for 3 minutes, add 1/4 cup of water, cover and steam for 8 minutes, until soft and 165°F (74°C) inside.",
      "Eat warm, or chill quickly and keep for up to 3 days.",
    ],
    tips: [
      "eoe": "Made without all six common trigger foods. Cut them in half and take small bites.",
      "pregnancy": "Reheat leftovers until steaming.",
      "liver": "Protein between meals helps protect muscle.",
      "ibd": "Leave out the chives during a flare or with a stricture.",
    ])

  private static let chickenRiceBalls = HomeRecipe(
    "chicken-rice-balls", "Soft chicken rice balls",
    "Protein and carbs in two bites, for after training or between meals.", .snack, servings: 3, minutes: 35,
    for: "t2_diabetes t1_diabetes eoe ibd ibs bodybuilding endurance weight_loss liver hypothyroid pregnancy hypertension heart_disease high_cholesterol",
    [
      .init(.chickenBreast, 170, 6, "oz"),
      .init(.whiteRice, 92, 0.5, "cup"),
      .init(.carrot, 61, 1, "medium"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.chives, 3, 1, "tbsp"),
    ],
    steps: [
      "Simmer the rice and finely grated carrot in 1 1/4 cups of water, covered, for 20 minutes, until soft and sticky.",
      "Poach the chicken in gently simmering water for 12 minutes, until it reaches 165°F (74°C), and shred it very finely.",
      "Mash everything together while warm. Roll into 9 balls with wet hands.",
      "Cool quickly, refrigerate within an hour and eat within a day.",
    ],
    tips: [
      "endurance": "Easy to carry. Keep them in a cool bag and eat within 2 hours.",
      "t1_diabetes": "Count the carbs of three balls, shown below.",
      "eoe": "Made without all six common trigger foods. Add a little water if they feel dry.",
      "pregnancy": "Cooked rice spoils quickly, so don't keep these past the next day.",
    ])
}
