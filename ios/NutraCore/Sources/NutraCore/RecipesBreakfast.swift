extension RecipeLibrary {
  static let breakfasts: [HomeRecipe] = [
    berryOats, eggScramble, tofuScramble, strawberryQuinoa, peachMillet, appleRicePorridge, turkeyHash,
    bananaPancakes, peanutOatmeal, cottageBowl, pepperEggWhites, blueberryCornPorridge, avocadoBeanToast, softEggsRice,
  ]

  private static let berryOats = HomeRecipe(
    "berry-overnight-oats", "Overnight oats with blueberries",
    "Oats and Greek yogurt that thicken in the fridge while you sleep.", .breakfast, servings: 2, minutes: 10,
    for: "t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol weight_loss pregnancy", mediterranean: true,
    [
      .init(.oats, 60, 0.75, "cup"),
      .init(.greekYogurt, 184, 0.75, "cup"),
      .init(.blueberries, 74, 0.5, "cup"),
      .init(.chia, 24, 2, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Stir the oats, yogurt, chia, cinnamon and 2/3 cup of water together in a bowl.",
      "Spoon into two jars, cover and refrigerate for at least 6 hours, up to 2 days.",
      "Top with the blueberries and eat cold, loosened with a splash of water if it is too thick.",
    ],
    tips: [
      "t2_diabetes": "Measure the oats: most of the carbs come from them.",
      "t1_diabetes": "Measure the oats and count the carbs shown below. The fat and fiber can slow the rise.",
      "high_cholesterol": "Oats bring beta-glucan, a soluble fiber that helps lower LDL cholesterol.",
      "pregnancy": "Use pasteurized yogurt.",
    ])

  private static let eggScramble = HomeRecipe(
    "spinach-mushroom-eggs", "Spinach and mushroom eggs on toast",
    "Soft vegetables folded through fully set eggs, on one slice of whole-wheat toast.", .breakfast, servings: 1, minutes: 12,
    for: "t2_diabetes t1_diabetes weight_loss hypothyroid pregnancy bodybuilding",
    [
      .init(.egg, 100, 2, "large"),
      .init(.spinach, 60, 2, "cup"),
      .init(.mushrooms, 70, 1, "cup"),
      .init(.oliveOil, 4.5, 1, "tsp"),
      .init(.wholeWheatBread, 32, 1, "slice"),
      .init(.blackPepper, 0.3, 0.125, "tsp"),
    ],
    steps: [
      "Slice the mushrooms. Cook them in the oil over medium heat for 5 minutes, until browned.",
      "Add the spinach and stir until it wilts and the pan looks dry.",
      "Beat the eggs with the pepper, pour them in and stir until set, with no liquid egg left (160°F / 71°C).",
      "Toast the bread and pile the eggs on top.",
    ],
    tips: [
      "hypothyroid": "Eggs bring iodine and selenium. Wait 30 to 60 minutes after your thyroid tablet before eating.",
      "pregnancy": "Cook until both yolk and white are firm.",
      "bodybuilding": "Add 3 egg whites for about 11 g more protein.",
    ])

  private static let tofuScramble = HomeRecipe(
    "turmeric-tofu-scramble", "Turmeric tofu scramble",
    "A savory egg-free breakfast with red pepper and spinach.", .breakfast, servings: 2, minutes: 15,
    for: "t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol weight_loss ibs",
    [
      .init(.tofu, 340, 12, "oz"),
      .init(.redPepper, 75, 0.5, "cup"),
      .init(.spinach, 60, 2, "cup"),
      .init(.scallionTops, 12, 2, "tbsp"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.turmeric, 1.5, 0.5, "tsp"),
      .init(.cumin, 1, 0.5, "tsp"),
      .init(.cornTortillas, 48, 2, "small"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Press the tofu in a clean towel for a few minutes, then crumble it.",
      "Soften the chopped pepper in the oil over medium heat for 3 minutes.",
      "Add the tofu, turmeric, cumin and salt. Cook for 5 minutes, stirring now and then.",
      "Stir in the spinach and scallion tops until wilted. Serve with the warmed tortillas.",
    ],
    tips: [
      "ibs": "Use firm or extra-firm tofu: silken tofu is high-FODMAP. Use only the green part of the scallions.",
      "hypertension": "Leave out the salt to save about 190 mg of sodium a serving.",
      "celiac": "Check that the tortillas say gluten-free.",
    ])

  private static let strawberryQuinoa = HomeRecipe(
    "strawberry-breakfast-quinoa", "Warm quinoa with strawberries and walnuts",
    "A nutty hot cereal without gluten or dairy.", .breakfast, servings: 2, minutes: 25,
    for: "hypertension heart_disease high_cholesterol ibs endurance pregnancy",
    [
      .init(.quinoa, 85, 0.5, "cup"),
      .init(.almondMilk, 262, 1, "cup"),
      .init(.strawberries, 125, 0.75, "cup"),
      .init(.walnuts, 24, 0.25, "cup"),
      .init(.mapleSyrup, 20, 1, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Simmer the quinoa with the almond milk, cinnamon and 1/2 cup of water for 15 minutes, until tender.",
      "Take off the heat, cover and rest for 5 minutes.",
      "Stir in the maple syrup and top with sliced strawberries and chopped walnuts.",
    ],
    tips: [
      "ibs": "Keep to this amount of strawberries: larger servings are high-FODMAP.",
      "high_cholesterol": "Walnuts replace saturated fat with omega-3 and other unsaturated fats.",
      "endurance": "Double the serving 2 to 3 hours before a long session.",
    ])

  private static let peachMillet = HomeRecipe(
    "peach-millet-porridge", "Peach and ginger millet porridge",
    "Creamy millet with soft peaches, free of the common EoE triggers.", .breakfast, servings: 2, minutes: 30,
    for: "eoe endurance hypertension heart_disease high_cholesterol",
    [
      .init(.millet, 100, 0.5, "cup"),
      .init(.peaches, 250, 1, "cup"),
      .init(.ginger, 4, 2, "tsp"),
      .init(.canolaOil, 4.5, 1, "tsp"),
      .init(.flax, 14, 2, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Toast the millet in a dry pan for 2 minutes, then add 2 1/2 cups of water and the grated ginger.",
      "Simmer with the lid on for 20 minutes, stirring often, until soft and creamy.",
      "Chop the peaches and stir them in with their juice, the oil, flaxseed and cinnamon. Warm through.",
    ],
    tips: [
      "eoe": "Cook it until soft and eat it slowly with water. Check the flaxseed label for shared equipment with nuts or wheat.",
      "endurance": "An easy source of carbs 2 to 4 hours before training.",
    ])

  private static let appleRicePorridge = HomeRecipe(
    "apple-cinnamon-rice-porridge", "Apple cinnamon rice porridge",
    "Very soft rice with applesauce: mild, low in potassium and easy to eat.", .breakfast, servings: 2, minutes: 35,
    for: "ckd eoe ibd hypertension",
    [
      .init(.whiteRice, 93, 0.5, "cup"),
      .init(.applesauce, 183, 0.75, "cup"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.mapleSyrup, 20, 1, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Rinse the rice. Simmer it with 3 cups of water for 25 to 30 minutes, stirring often, until very soft and broken down.",
      "Stir in the applesauce, oil, maple syrup and cinnamon and warm through.",
      "Add a little hot water if it thickens as it stands.",
    ],
    tips: [
      "ckd": "Low in protein, so count it toward the plan your dietitian gave you. If fluids are limited, count the water.",
      "ibd": "Gentle during a flare. Add egg or smooth nut butter, if you tolerate them, for more protein.",
      "eoe": "Made without all six common trigger foods.",
    ])

  private static let turkeyHash = HomeRecipe(
    "turkey-sweet-potato-hash", "Turkey and sweet potato hash",
    "One pan, mild herbs and plenty of protein to start the day.", .breakfast, servings: 2, minutes: 25,
    for: "eoe t2_diabetes t1_diabetes hypothyroid liver bodybuilding pregnancy hypertension heart_disease",
    [
      .init(.groundTurkey, 227, 8, "oz"),
      .init(.sweetPotato, 266, 2, "cup"),
      .init(.zucchini, 124, 1, "cup"),
      .init(.scallionTops, 12, 2, "tbsp"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.thyme, 1, 1, "tsp"),
      .init(.paprika, 1.2, 0.5, "tsp"),
    ],
    steps: [
      "Cut the sweet potato into 1/2-inch cubes. Cook in half the oil with a splash of water, covered, for 8 minutes.",
      "Push to the side, add the rest of the oil and the turkey, and break it up as it browns.",
      "Add the diced zucchini, thyme and paprika. Cook for 5 minutes, until the turkey reaches 165°F (74°C).",
      "Scatter with the scallion tops.",
    ],
    tips: [
      "eoe": "Break the turkey into small, moist pieces and take small bites.",
      "liver": "A good morning protein. Keep it salt-free and add pepper or lemon instead.",
      "t2_diabetes": "The carbs are nearly all from the sweet potato, so measure it.",
    ])

  private static let bananaPancakes = HomeRecipe(
    "banana-oat-pancakes", "Gluten-free banana oat pancakes",
    "Blender pancakes from oats, banana and eggs, with no flour.", .breakfast, servings: 2, minutes: 20,
    for: "endurance bodybuilding pregnancy",
    [
      .init(.oats, 120, 1.5, "cup"),
      .init(.banana, 177, 1.5, "medium"),
      .init(.egg, 100, 2, "large"),
      .init(.eggWhite, 99, 3, "large"),
      .init(.greekYogurt, 123, 0.5, "cup"),
      .init(.bakingPowder, 4.6, 1, "tsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
      .init(.canolaOil, 4.5, 1, "tsp"),
    ],
    steps: [
      "Blend everything except the oil until smooth, then rest for 5 minutes to thicken.",
      "Brush a nonstick pan with the oil over medium-low heat. Pour in 1/4 cup of batter for each pancake.",
      "Flip when bubbles form, after about 2 minutes. Cook until firm in the middle with no wet batter (160°F / 71°C).",
    ],
    tips: [
      "celiac": "Ordinary oats often touch wheat. Use only oats labeled gluten-free, and ask your care team first.",
      "endurance": "Good after a morning session: carbs and protein together.",
      "pregnancy": "Don't taste the raw batter: it has egg in it.",
    ])

  private static let peanutOatmeal = HomeRecipe(
    "peanut-banana-oatmeal", "Peanut butter and banana oatmeal",
    "A big, steady bowl for training days.", .breakfast, servings: 2, minutes: 10,
    for: "endurance bodybuilding",
    [
      .init(.oats, 120, 1.5, "cup"),
      .init(.milk, 488, 2, "cup"),
      .init(.banana, 236, 2, "medium"),
      .init(.peanutButter, 32, 2, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Simmer the oats with the milk and 1 cup of water for 5 minutes, stirring.",
      "Mash one of the bananas into the oats with the cinnamon.",
      "Top with the other banana, sliced, and the peanut butter.",
    ],
    tips: [
      "endurance": "Eat it 2 to 3 hours before a long effort. Halve the peanut butter if fat sits heavily.",
      "bodybuilding": "Stir in 1/2 cup of Greek yogurt at the end for about 12 g more protein.",
    ])

  private static let cottageBowl = HomeRecipe(
    "cottage-cheese-berry-bowl", "Cottage cheese and raspberry bowl",
    "High in protein, low in carbs and ready in five minutes.", .breakfast, servings: 2, minutes: 5,
    for: "t2_diabetes t1_diabetes hypertension heart_disease high_cholesterol weight_loss hypothyroid liver bodybuilding pregnancy",
    [
      .init(.cottageCheese, 400, 1.75, "cup"),
      .init(.raspberries, 123, 1, "cup"),
      .init(.almonds, 24, 3, "tbsp"),
      .init(.flax, 14, 2, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Divide the cottage cheese between two bowls.",
      "Top with the raspberries, chopped almonds, flaxseed and cinnamon.",
    ],
    tips: [
      "hypertension": "Regular cottage cheese has 30 times the sodium. Look for \"no salt added\".",
      "liver": "Works as a late-evening snack too: protein before the overnight fast.",
      "pregnancy": "Check that the cottage cheese is pasteurized, and wash the berries well.",
      "hypothyroid": "Calcium blocks thyroid tablets. Keep dairy 4 hours away from your dose.",
    ])

  private static let pepperEggWhites = HomeRecipe(
    "pepper-egg-white-omelet", "Red pepper and chive egg-white omelet",
    "Protein with very little phosphorus, because the yolks stay out.", .breakfast, servings: 1, minutes: 12,
    for: "ckd hypertension heart_disease high_cholesterol weight_loss t2_diabetes t1_diabetes",
    [
      .init(.eggWhite, 132, 4, "large"),
      .init(.redPepper, 50, 0.333, "cup"),
      .init(.onion, 20, 2, "tbsp"),
      .init(.chives, 3, 1, "tbsp"),
      .init(.oliveOil, 6.75, 0.5, "tbsp"),
      .init(.blackPepper, 0.3, 0.125, "tsp"),
    ],
    steps: [
      "Soften the diced pepper and onion in the oil over medium heat for 5 minutes.",
      "Whisk the egg whites with the black pepper until frothy and pour them over.",
      "Cook until completely set and white all the way through (160°F / 71°C), then fold.",
      "Scatter with the chives.",
    ],
    tips: [
      "ckd": "Egg white is a low-phosphorus protein. Don't use a salt substitute: most are potassium.",
      "t1_diabetes": "Very few carbs, so you may need to add a measured serving of bread or fruit.",
    ])

  private static let blueberryCornPorridge = HomeRecipe(
    "blueberry-corn-porridge", "Corn porridge with warm blueberries",
    "Smooth cornmeal topped with berries that burst as they heat.", .breakfast, servings: 2, minutes: 15,
    for: "ckd eoe hypertension heart_disease high_cholesterol ibs",
    [
      .init(.cornmeal, 80, 0.5, "cup"),
      .init(.blueberries, 111, 0.75, "cup"),
      .init(.canolaOil, 9, 2, "tsp"),
      .init(.mapleSyrup, 20, 1, "tbsp"),
      .init(.cinnamon, 1.3, 0.5, "tsp"),
    ],
    steps: [
      "Whisk the cornmeal into 2 1/2 cups of cold water, then bring to a simmer, whisking.",
      "Cook over low heat for 8 to 10 minutes, stirring often, until thick. Stir in the oil and cinnamon.",
      "Warm the blueberries with the maple syrup for 2 minutes, until juicy, and spoon them over.",
    ],
    tips: [
      "ckd": "Made with water, not milk, which keeps phosphorus and potassium low.",
      "celiac": "Corn has no gluten, but check that the cornmeal is labeled gluten-free.",
      "ibs": "Keep to this amount of blueberries a serving.",
    ])

  private static let avocadoBeanToast = HomeRecipe(
    "white-bean-avocado-toast", "White bean and avocado toast",
    "Creamy beans stretch the avocado and add fiber.", .breakfast, servings: 2, minutes: 10,
    for: "hypertension heart_disease high_cholesterol t2_diabetes t1_diabetes weight_loss pregnancy", mediterranean: true,
    [
      .init(.wholeWheatBread, 64, 2, "slice"),
      .init(.whiteBeans, 89, 0.5, "cup"),
      .init(.avocado, 75, 0.5, "medium"),
      .init(.tomato, 92, 0.75, "medium"),
      .init(.lemonJuice, 15, 1, "tbsp"),
      .init(.blackPepper, 0.6, 0.25, "tsp"),
    ],
    steps: [
      "Mash the drained beans with the avocado, lemon juice and pepper.",
      "Toast the bread and spread the mash over it.",
      "Top with sliced tomato.",
    ],
    tips: [
      "hypertension": "Most of the sodium is in the bread: pick one under 120 mg a slice.",
      "pregnancy": "Beans and avocado are good sources of folate. Wash the avocado before cutting it.",
      "high_cholesterol": "Beans are one of the best sources of soluble fiber.",
    ])

  private static let softEggsRice = HomeRecipe(
    "egg-drop-rice", "Silky egg and ginger rice",
    "Eggs stirred into soft rice until just set through: gentle food for hard days.", .breakfast, servings: 2, minutes: 30,
    for: "ibd ibs liver hypothyroid",
    [
      .init(.whiteRice, 93, 0.5, "cup"),
      .init(.egg, 150, 3, "large"),
      .init(.eggWhite, 99, 3, "large"),
      .init(.carrot, 61, 1, "medium"),
      .init(.ginger, 4, 2, "tsp"),
      .init(.oliveOil, 9, 2, "tsp"),
      .init(.chives, 6, 2, "tbsp"),
      .init(.salt, 1, 0.167, "tsp"),
    ],
    steps: [
      "Simmer the rice, finely grated carrot and ginger in 3 cups of water for 20 to 25 minutes, until very soft.",
      "Beat the eggs and whites. Pour them in slowly while stirring, and keep it bubbling for 2 minutes.",
      "Check that no runny egg is left (160°F / 71°C). Stir in the oil, salt and finely cut chives.",
    ],
    tips: [
      "ibd": "Soft, low in fiber and with good protein. Leave out the chives during a flare or with a stricture.",
      "liver": "Leave out the salt if you retain fluid.",
      "ibs": "Chives give an onion taste without the FODMAPs.",
    ])
}
