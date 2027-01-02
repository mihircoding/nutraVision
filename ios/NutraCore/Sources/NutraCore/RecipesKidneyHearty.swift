/// For kidney disease without diabetes: filling plates whose energy comes from white grains, fruit and oil, so that a
/// small portion of protein doesn't mean too little food.
extension RecipeLibrary {
  static let kidneyHearty: [HomeRecipe] = [
    blueberryRicePancakes, pearRicePorridge, oliveOilPasta, cranberryChickenRice, pineappleChickenRice, butternutRicePot,
    lemonTapioca,
  ]

  private static let blueberryRicePancakes = HomeRecipe(
    "blueberry-rice-pancakes", "Gluten-free blueberry rice pancakes",
    "Light pancakes from rice flour and egg whites, with berries and maple syrup.", .breakfast, servings: 2, minutes: 25,
    for: "ckd hypertension heart_disease high_cholesterol ibs endurance hypothyroid",
    [
      .init(.riceFlour, 160, 1, "cup"),
      .init(.eggWhite, 99, 3, "large"),
      .init(.blueberries, 111, 0.75, "cup"),
      .init(.canolaOil, 40, 3, "tbsp"),
      .init(.mapleSyrup, 40, 2, "tbsp"),
      .init(.bakingPowder, 2.3, 0.5, "tsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Whisk the rice flour, baking powder and cinnamon with the egg whites, 2 tbsp of the oil and 3/4 cup of water. Rest for 10 minutes.",
      "Stir in half the blueberries. Fry in the rest of the oil, 1/4 cup of batter at a time, over medium-low heat.",
      "Flip when the edges look dry, after about 3 minutes. Cook until firm in the middle with no wet batter (160°F / 71°C).",
      "Warm the rest of the blueberries with the maple syrup and spoon over.",
    ],
    tips: [
      "ckd": "Baking powder is high in sodium and phosphorus, so the recipe uses only a little. Pancake mixes have far more.",
      "ibs": "Keep to this amount of blueberries a serving.",
      "endurance": "Eat it 2 to 3 hours before a long session.",
    ])

  private static let pearRicePorridge = HomeRecipe(
    "pear-ginger-rice-porridge", "Pear and ginger rice porridge",
    "Very soft rice, sweet pears and enough oil to keep you going.", .breakfast, servings: 2, minutes: 35,
    for: "ckd eoe ibd hypertension heart_disease high_cholesterol endurance hypothyroid",
    [
      .init(.whiteRice, 139, 0.75, "cup"),
      .init(.pears, 248, 1, "cup"),
      .init(.canolaOil, 40, 3, "tbsp"),
      .init(.mapleSyrup, 20, 1, "tbsp"),
      .init(.ginger, 4, 2, "tsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Simmer the rice and grated ginger in 4 cups of water for 30 minutes, stirring often, until very soft and creamy.",
      "Finely chop the pears and stir them in with their juice, the oil, maple syrup and cinnamon. Warm through.",
    ],
    tips: [
      "ckd": "Canned pears are a lower-potassium fruit. If fluids are limited, count the water.",
      "ibd": "Smooth and low in fiber for a flare. Blend the pears if you have a stricture.",
      "eoe": "Made without all six common trigger foods.",
    ])

  private static let oliveOilPasta = HomeRecipe(
    "zucchini-basil-olive-oil-pasta", "Zucchini and basil pasta with olive oil",
    "Silky ribbons of zucchini, garlic and plenty of good oil.", .lunch, servings: 2, minutes: 20,
    for: "ckd hypertension heart_disease high_cholesterol endurance hypothyroid", mediterranean: true,
    [
      .init(.whitePasta, 170, 6, "oz"),
      .init(.zucchini, 186, 1.5, "cup"),
      .init(.oliveOil, 47, 3.5, "tbsp"),
      .init(.garlic, 6, 2, "clove"),
      .init(.basil, 12, 0.5, "cup"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Boil the pasta in unsalted water until tender. Keep 1/2 cup of the cooking water.",
      "Meanwhile, soften the sliced garlic and zucchini ribbons in half the oil for 5 minutes.",
      "Toss in the pasta, the rest of the oil, the lemon juice and a splash of cooking water until glossy.",
      "Finish with torn basil and the pepper.",
    ],
    tips: [
      "ckd": "White pasta has about half the potassium and phosphorus of whole-wheat. Skip the cheese: it is high in phosphorus.",
      "hypertension": "Lemon and basil replace the salt in the cooking water.",
    ])

  private static let cranberryChickenRice = HomeRecipe(
    "cranberry-pecan-chicken-rice", "Cranberry and pecan chicken rice",
    "Tart berries, toasted nuts and a little chicken through fluffy rice.", .lunch, servings: 3, minutes: 30,
    for: "ckd hypertension heart_disease high_cholesterol endurance hypothyroid",
    [
      .init(.whiteRice, 230, 1.25, "cup"),
      .init(.chickenBreast, 142, 5, "oz"),
      .init(.cranberries, 100, 1, "cup"),
      .init(.pecans, 27, 0.25, "cup"),
      .init(.oliveOil, 47, 3.5, "tbsp"),
      .init(.mapleSyrup, 40, 2, "tbsp"),
      .init(.ciderVinegar, 15, 1, "tbsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
    ],
    steps: [
      "Cook the rice in 2 1/2 cups of water, covered, for 15 to 18 minutes.",
      "Fry the diced chicken in 1 tbsp of the oil for 6 to 8 minutes, until it reaches 165°F (74°C).",
      "Simmer the cranberries with the maple syrup and 2 tbsp of water for 4 minutes, until they pop.",
      "Mix everything with the rest of the oil and the vinegar. Top with the chopped pecans and parsley.",
    ],
    tips: [
      "ckd": "Cranberries are one of the fruits lowest in potassium. Use them fresh or frozen.",
      "endurance": "Mostly rice, so it refuels well after a long session.",
    ])

  private static let pineappleChickenRice = HomeRecipe(
    "pineapple-chicken-fried-rice", "Pineapple chicken fried rice",
    "Sweet and gingery, with crisp cabbage and no soy sauce.", .dinner, servings: 3, minutes: 30,
    for: "ckd eoe ibs hypertension heart_disease high_cholesterol endurance hypothyroid",
    [
      .init(.whiteRice, 230, 1.25, "cup"),
      .init(.chickenBreast, 170, 6, "oz"),
      .init(.pineapple, 165, 1, "cup"),
      .init(.cabbage, 134, 1.5, "cup"),
      .init(.canolaOil, 60, 4.5, "tbsp"),
      .init(.ginger, 12, 2, "tbsp"),
      .init(.limeJuice, 30, 2, "tbsp"),
      .init(.scallionTops, 12, 2, "tbsp"),
    ],
    steps: [
      "Cook the rice in 2 1/2 cups of water, covered, for 15 to 18 minutes. Spread it out to cool.",
      "Stir-fry the chicken in small pieces in 1 tbsp of the oil for 6 to 8 minutes, until it reaches 165°F (74°C). Set aside.",
      "Cook the shredded cabbage, pineapple and ginger in the rest of the oil for 4 minutes.",
      "Add the rice, chicken and lime juice and fry until hot. Scatter with the scallion tops.",
    ],
    tips: [
      "ckd": "White rice and pineapple bring energy with very little potassium or phosphorus.",
      "eoe": "Cut the chicken small, and cook the cabbage until tender.",
      "ibs": "Use only the green part of the scallions.",
    ])

  private static let butternutRicePot = HomeRecipe(
    "butternut-chicken-rice-pot", "Soft butternut and chicken rice",
    "Stirred until creamy, like a risotto, but without butter or cheese.", .dinner, servings: 3, minutes: 45,
    for: "ckd eoe ibd ibs hypertension heart_disease high_cholesterol endurance hypothyroid",
    [
      .init(.whiteRice, 230, 1.25, "cup"),
      .init(.chickenThigh, 170, 6, "oz"),
      .init(.butternut, 133, 0.95, "cup"),
      .init(.oliveOil, 54, 4, "tbsp"),
      .init(.lemonJuice, 30, 2, "tbsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.parsley, 7.5, 2, "tbsp"),
    ],
    steps: [
      "Brown the chicken in small pieces in 1 tbsp of the oil for 5 minutes. Add the finely diced squash and the thyme.",
      "Stir in the rice. Add 5 cups of hot water, a cup at a time, stirring often, for 30 minutes, until everything is very soft and creamy.",
      "Check that the chicken has reached 165°F (74°C).",
      "Beat in the rest of the oil and the lemon juice, and finish with finely chopped parsley.",
    ],
    tips: [
      "ckd": "Butternut is high in potassium, so the recipe uses only a little for color and sweetness.",
      "ibd": "Leave out the parsley if you have a stricture.",
      "ibs": "Keep to this amount of squash a serving.",
      "eoe": "Made without all six common trigger foods.",
    ])

  private static let lemonTapioca = HomeRecipe(
    "lemon-ginger-tapioca", "Lemon and ginger tapioca",
    "Soft, see-through pearls in a sharp, sweet syrup.", .snack, servings: 3, minutes: 30,
    for: "ckd eoe ibd ibs hypertension heart_disease high_cholesterol endurance hypothyroid",
    [
      .init(.tapioca, 114, 0.75, "cup"),
      .init(.mapleSyrup, 60, 3, "tbsp"),
      .init(.canolaOil, 27, 2, "tbsp"),
      .init(.lemonJuice, 45, 3, "tbsp"),
      .init(.ginger, 4, 2, "tsp"),
    ],
    steps: [
      "Simmer the small tapioca pearls in 3 cups of water for 15 to 20 minutes, stirring often, until soft and clear.",
      "Take off the heat. Whisk in the maple syrup, oil, lemon juice and finely grated ginger.",
      "Spoon into three bowls. Eat warm, or chill for up to 2 days.",
    ],
    tips: [
      "ckd": "Energy with almost no potassium, phosphorus, sodium or protein.",
      "ibd": "Smooth and very low in fiber for a flare.",
      "eoe": "Made without all six common trigger foods. Use small pearls, never large chewy ones.",
      "endurance": "Easy carbs an hour or two before training.",
    ])
}
