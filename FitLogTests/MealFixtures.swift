import Foundation
@testable import FitLog

/// Real Gemini options (written for made-up test people) and the checking context of each person.
enum MealFixtures {
    static let kimchiScramble = #"""
{"options": [{"name": "Korean Tofu and TVP Kimchi Scramble", "prepMinutes": 15, "ingredients": [{"name": "Extra firm tofu", "grams": 200, "kcal": 182, "protein": 20, "carbs": 4.6, "fat": 11}, {"name": "Textured vegetable protein (TVP)", "grams": 30, "kcal": 99.9, "protein": 15, "carbs": 9.9, "fat": 0.3}, {"name": "Kimchi", "grams": 80, "kcal": 12, "protein": 0.96, "carbs": 1.92, "fat": 0.48}, {"name": "Sesame oil", "grams": 5, "kcal": 44.2, "protein": 0, "carbs": 0, "fat": 5}, {"name": "Soy sauce", "grams": 15, "kcal": 7.95, "protein": 1.2, "carbs": 0.74, "fat": 0}, {"name": "Scallions", "grams": 30, "kcal": 9.6, "protein": 0.55, "carbs": 2.2, "fat": 0.06}, {"name": "Spinach", "grams": 50, "kcal": 11.5, "protein": 1.43, "carbs": 1.82, "fat": 0.2}], "steps": ["Rehydrate TVP in 60 ml of hot water for 5 minutes.", "Heat sesame oil in a non-stick skillet over medium heat.", "Crumble the extra firm tofu into the pan and stir-fry with TVP for 4 minutes.", "Add chopped kimchi, spinach, and soy sauce, stirring until spinach wilts.", "Garnish with chopped scallions and serve hot."]}]}
"""#

    static let congee = #"""
{"options": [{"name": "Japanese Protein Congee with Edamame", "prepMinutes": 25, "ingredients": [{"name": "White rice", "grams": 35, "kcal": 127.75, "protein": 2.5, "carbs": 27.98, "fat": 0.23}, {"name": "Soy protein isolate", "grams": 25, "kcal": 95, "protein": 22, "carbs": 0.5, "fat": 0.5}, {"name": "Shelled edamame", "grams": 80, "kcal": 96.8, "protein": 9.53, "carbs": 7.13, "fat": 4.16}, {"name": "Shiitake mushrooms", "grams": 40, "kcal": 13.6, "protein": 0.9, "carbs": 2.72, "fat": 0.2}, {"name": "Sesame oil", "grams": 3, "kcal": 26.52, "protein": 0, "carbs": 0, "fat": 3}, {"name": "Soy sauce", "grams": 15, "kcal": 7.95, "protein": 1.2, "carbs": 0.74, "fat": 0}], "steps": ["Combine raw rice and 350 ml of water in a small pot and bring to a simmer.", "Cook rice for 15 minutes until soft and porridge-like.", "Whisk soy protein isolate with 50 ml cool water and stir into the congee.", "Add sliced shiitake mushrooms, edamame, soy sauce, and sesame oil.", "Simmer for 5 additional minutes and serve warm."]}]}
"""#

    static let tunaSalad = #"""
{"options": [{"name": "Grilled Tuna Mediterranean Salad with White Beans", "prepMinutes": 25, "ingredients": [{"name": "Raw Yellowfin Tuna Steak", "grams": 180, "kcal": 196, "protein": 43.9, "carbs": 0.0, "fat": 1.8}, {"name": "Dry Quinoa", "grams": 30, "kcal": 110, "protein": 4.2, "carbs": 19.2, "fat": 1.8}, {"name": "Canned White Beans (Cannellini)", "grams": 100, "kcal": 84, "protein": 5.3, "carbs": 15.2, "fat": 0.4}, {"name": "Olive Oil", "grams": 8, "kcal": 71, "protein": 0.0, "carbs": 0.0, "fat": 8.0}, {"name": "Mixed Salad Greens", "grams": 100, "kcal": 17, "protein": 1.3, "carbs": 3.3, "fat": 0.2}, {"name": "Cherry Tomatoes", "grams": 100, "kcal": 18, "protein": 0.9, "carbs": 3.9, "fat": 0.2}, {"name": "Kalamata Olives", "grams": 20, "kcal": 30, "protein": 0.2, "carbs": 1.2, "fat": 3.0}], "steps": ["Rinse quinoa and cook in 60 ml water for 12-15 minutes until fluffy.", "Season tuna steak with salt, pepper, and lemon juice.", "Heat half the olive oil in a pan and sear tuna for 2-3 minutes per side; slice once rested.", "Toss mixed greens, cooked quinoa, rinsed white beans, halved tomatoes, and olives with remaining olive oil.", "Top salad with sliced grilled tuna."]}]}
"""#

    static let eggScramble = #"""
{"options": [{"name": "Mexican Egg and Black Bean Scramble", "prepMinutes": 15, "ingredients": [{"name": "Eggs", "grams": 200, "kcal": 286, "protein": 25.1, "carbs": 1.4, "fat": 19.0}, {"name": "Black beans", "grams": 150, "kcal": 515, "protein": 33.0, "carbs": 92.4, "fat": 2.1}, {"name": "Avocado", "grams": 70, "kcal": 112, "protein": 1.4, "carbs": 6.0, "fat": 10.2}, {"name": "Olive oil", "grams": 10, "kcal": 88, "protein": 0.0, "carbs": 0.0, "fat": 10.0}], "steps": ["Boil or cook the raw black beans beforehand until tender.", "Heat olive oil in a skillet over medium heat.", "Whisk eggs and pour them into the skillet, scrambling until just set.", "Fold in the cooked black beans and warm through.", "Top with sliced avocado and serve."]}]}
"""#

    static let paneerThepla = #"""
{"options": [{"name": "High-Protein Methi and Paneer Thepla with Greek Yogurt", "prepMinutes": 25, "ingredients": [{"name": "Whole wheat flour", "grams": 70, "kcal": 237.3, "protein": 9.59, "carbs": 50.82, "fat": 1.33}, {"name": "Soy flour, defatted", "grams": 40, "kcal": 131.6, "protein": 18.8, "carbs": 15.36, "fat": 0.48}, {"name": "Low-fat cottage cheese (Paneer substitute)", "grams": 50, "kcal": 40.5, "protein": 5.23, "carbs": 2.38, "fat": 1.14}, {"name": "Nonfat Greek Yogurt", "grams": 150, "kcal": 88.5, "protein": 15.45, "carbs": 5.4, "fat": 0.6}, {"name": "Ghee", "grams": 7, "kcal": 61.3, "protein": 0.02, "carbs": 0.0, "fat": 6.96}, {"name": "Fresh Fenugreek (Methi) leaves", "grams": 50, "kcal": 15.0, "protein": 1.5, "carbs": 2.0, "fat": 0.0}], "steps": ["Grate the low-fat paneer (cottage cheese) and finely chop the methi leaves.", "In a bowl, mix wheat flour, soy flour, paneer, methi, and basic Gujarati spices (turmeric, chili powder, hing).", "Knead into a soft dough using a little water if needed.", "Roll into thin circles and cook on a hot tawa using ghee until golden brown spots appear on both sides.", "Serve warm with the nonfat Greek yogurt as a dip."]}]}
"""#

    static var vegan: MealCheckContext {
        var food = FoodAnswers.defaults
        food.diet = .vegan
        food.allergies = [.peanuts]
        food.cookMinutes = 30
        return MealCheckContext(food: food, kcal: 375, protein: 34, takenNames: [])
    }

    static var pescatarianCeliac: MealCheckContext {
        var food = FoodAnswers.defaults
        food.diet = .pescatarian
        food.allergies = [.gluten]
        food.cookMinutes = 45
        return MealCheckContext(food: food, kcal: 522, protein: 38, takenNames: [])
    }

    static var vegetarianNoEggs: MealCheckContext {
        var food = FoodAnswers.defaults
        food.diet = .vegetarianNoEggs
        return MealCheckContext(food: food, kcal: 570, protein: 39, takenNames: [])
    }

    static var meatLactose: MealCheckContext {
        var food = FoodAnswers.defaults
        food.diet = .meat
        food.allergies = [.milk]
        return MealCheckContext(food: food, kcal: 642, protein: 40, takenNames: [])
    }
}
