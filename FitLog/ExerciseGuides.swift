import SwiftUI

// How to do each exercise and stretch. Plan text only: never saved in the log.

struct ExerciseGuide {
    let steps: [String]
    let muscles: String
    let tip: String?
}

struct Stretch: Identifiable {
    let id: String
    let name: String
}

// Wednesday mobility. These ids exist only for guides.
let mobilityStretches: [Stretch] = [
    Stretch(id: "hipflexor", name: "Hip flexor stretch"),
    Stretch(id: "hamstring", name: "Hamstring stretch"),
    Stretch(id: "tspine", name: "Thoracic rotation"),
    Stretch(id: "childpose", name: "Child’s pose")
]

let exerciseGuides: [String: ExerciseGuide] = [
    // Lower A
    "gsq": ExerciseGuide(
        steps: [
            "Hold one dumbbell upright against your chest, both hands under the top end.",
            "Stand with feet a little wider than your shoulders, toes turned out slightly.",
            "Sit down between your heels, keeping your chest up and elbows inside your knees.",
            "Go as low as you can with a flat back, then drive through your whole foot to stand."
        ],
        muscles: "Quads, glutes, core",
        tip: "Knees caving in. Push them out in line with your toes."
    ),
    "drdl": ExerciseGuide(
        steps: [
            "Stand tall with a dumbbell in each hand in front of your thighs.",
            "Soften your knees, then push your hips back like closing a car door with your bum.",
            "Slide the weights down your legs until you feel a strong hamstring stretch, usually just below the knee.",
            "Squeeze your glutes to bring your hips forward and stand up."
        ],
        muscles: "Hamstrings, glutes, lower back",
        tip: "Rounding your back. Keep your chest proud and stop where your back would start to bend."
    ),
    "rlunge": ExerciseGuide(
        steps: [
            "Stand tall, holding dumbbells at your sides or no weight at first.",
            "Step one foot back and lower until both knees are bent about 90°.",
            "Keep most of your weight on the front heel.",
            "Push through the front foot to bring the back leg forward. Finish all reps on one side, then switch."
        ],
        muscles: "Quads, glutes",
        tip: "Stepping too short. Take a long enough step that your front shin stays fairly upright."
    ),
    "lcurl": ExerciseGuide(
        steps: [
            "Set the pad so it sits just above your heels, with your knees in line with the machine’s pivot.",
            "Hold the handles and keep your hips pressed into the seat or bench.",
            "Curl your heels toward your bum as far as you can.",
            "Lower slowly over about 2 seconds."
        ],
        muscles: "Hamstrings",
        tip: "Hips lifting to swing the weight. Use a weight you can control all the way."
    ),
    "calf": ExerciseGuide(
        steps: [
            "Stand with the balls of your feet on a step or plate, heels hanging off. Hold something for balance.",
            "Lower your heels until you feel a stretch in your calves.",
            "Rise up as high as you can onto your toes and pause for a second.",
            "Lower slowly."
        ],
        muscles: "Calves",
        tip: "Bouncing quickly. Pause at the top and bottom of every rep."
    ),
    "deadbug": ExerciseGuide(
        steps: [
            "Lie on your back with arms pointing at the ceiling and knees bent 90° above your hips.",
            "Press your lower back flat into the floor.",
            "Slowly reach one arm back over your head toward the floor while you lower the opposite leg.",
            "Return and switch sides. Breathe out as you reach."
        ],
        muscles: "Deep core, abs",
        tip: "Lower back lifting off the floor. Only go as far as you can keep it flat."
    ),

    // Upper A
    "dbbench": ExerciseGuide(
        steps: [
            "Sit on a flat bench with dumbbells on your thighs, then lie back and bring them up over your chest.",
            "Squeeze your shoulder blades together and keep your feet flat on the floor.",
            "Lower the dumbbells to the sides of your chest, elbows about 45° from your body.",
            "Press up until your arms are straight, bringing the weights slightly together.",
            "To finish, bring the weights to your chest and rock up to sitting with them on your thighs."
        ],
        muscles: "Chest, front shoulders, triceps",
        tip: "Elbows flared straight out to the sides. Tuck them a little to protect your shoulders."
    ),
    "cablerow": ExerciseGuide(
        steps: [
            "Sit with feet on the platform, knees slightly bent, holding the handle with straight arms.",
            "Sit tall with your chest up.",
            "Pull the handle to your belly, driving your elbows back and squeezing your shoulder blades.",
            "Let your arms straighten slowly without rounding forward."
        ],
        muscles: "Upper back, lats, biceps",
        tip: "Leaning far back to move the weight. Your torso should barely move."
    ),
    "incdb": ExerciseGuide(
        steps: [
            "Set the bench to a low incline, about 30°.",
            "Lie back with the dumbbells over your upper chest, shoulder blades pulled together.",
            "Lower the weights to the top of your chest.",
            "Press up and slightly in until your arms are straight.",
            "To finish, bring the weights to your chest and rock up to sitting with them on your thighs."
        ],
        muscles: "Upper chest, front shoulders, triceps",
        tip: "Bench set too steep. Above about 45° it becomes a shoulder press."
    ),
    "dbrow": ExerciseGuide(
        steps: [
            "Put one knee and the same hand on a bench, back flat and roughly parallel to the floor.",
            "Hold a dumbbell in the other hand with your arm hanging straight.",
            "Pull the dumbbell toward your hip, keeping your elbow close to your side.",
            "Lower until your arm is straight. Finish all reps, then switch sides."
        ],
        muscles: "Lats, upper back, biceps",
        tip: "Twisting your body to lift. Keep your shoulders square to the floor."
    ),
    "facepull": ExerciseGuide(
        steps: [
            "Set a cable with the rope attachment at about forehead height.",
            "Hold the rope with thumbs pointing back and step back until your arms are straight.",
            "Pull the rope toward your face, splitting the ends apart beside your ears.",
            "Pause with elbows high, then return slowly."
        ],
        muscles: "Rear shoulders, upper back",
        tip: "Going too heavy. This is a light, controlled exercise for shoulder health."
    ),
    "pushdown": ExerciseGuide(
        steps: [
            "Set a cable high with a straight bar or rope.",
            "Stand close, elbows pinned to your sides.",
            "Push down until your arms are fully straight, moving only at the elbows.",
            "Let the bar rise slowly until your forearms are just above parallel to the floor."
        ],
        muscles: "Triceps",
        tip: "Elbows drifting forward. Keep them tucked at your sides."
    ),
    "dbcurl": ExerciseGuide(
        steps: [
            "Stand with a dumbbell in each hand, palms facing forward.",
            "Keep your elbows at your sides.",
            "Curl the weights up toward your shoulders.",
            "Lower slowly until your arms are straight."
        ],
        muscles: "Biceps",
        tip: "Swinging your body. If you need to rock to lift it, go lighter."
    ),

    // Lower B
    "legpress": ExerciseGuide(
        steps: [
            "Sit with your back flat on the pad and feet shoulder width in the middle of the platform.",
            "Release the safety handles.",
            "Lower the platform until your knees are bent about 90°, keeping your lower back on the pad.",
            "Press through your whole foot until your legs are almost straight. Don’t lock your knees.",
            "When you finish, lock the safety handles before you take your feet off."
        ],
        muscles: "Quads, glutes",
        tip: "Going so deep your hips curl off the pad. Stop just before that point."
    ),
    "hipthrust": ExerciseGuide(
        steps: [
            "Sit with your upper back against the edge of a bench and a dumbbell or bar across your hips. Use a pad.",
            "Plant your feet flat, about hip width, so your shins are vertical at the top.",
            "Tuck your chin and drive through your heels to lift your hips until your body is flat from shoulders to knees.",
            "Squeeze your glutes for a second, then lower."
        ],
        muscles: "Glutes, hamstrings",
        tip: "Arching your lower back at the top. Keep your ribs down and finish with your glutes."
    ),
    "backext": ExerciseGuide(
        steps: [
            "Set the pad just below your hip bones so you can bend freely at the hips.",
            "Cross your arms over your chest.",
            "Lower your upper body by bending at the hips, keeping your back flat.",
            "Squeeze your glutes to rise until your body is in a straight line. Don’t lean back past it."
        ],
        muscles: "Glutes, hamstrings, lower back",
        tip: "Swinging up past straight. Stop when your body forms one line."
    ),
    "stepup": ExerciseGuide(
        steps: [
            "Stand facing a low box or bench, mid-shin to knee height, a dumbbell in each hand. Start low.",
            "Place one whole foot on the box.",
            "Push through that heel to stand up on the box, without pushing off the back foot.",
            "Lower the other foot to the floor slowly, keeping the working foot on the box. Finish all reps on one side, then switch."
        ],
        muscles: "Quads, glutes",
        tip: "Bouncing off the floor leg. Let the top leg do the work."
    ),
    "legext": ExerciseGuide(
        steps: [
            "Sit with your knees in line with the machine’s pivot and the pad on the front of your lower shins.",
            "Hold the handles to keep your hips down.",
            "Straighten your legs fully and squeeze your thighs for a second.",
            "Lower slowly."
        ],
        muscles: "Quads",
        tip: "Kicking the weight up fast. Control it both ways."
    ),
    "sideplank": ExerciseGuide(
        steps: [
            "Lie on your side with your elbow under your shoulder and legs straight, feet stacked.",
            "Lift your hips so your body is one straight line from head to feet.",
            "Hold for the time, breathing steadily.",
            "Lower, then switch sides."
        ],
        muscles: "Side abs, core, hips",
        tip: "Hips sagging. Stack your shoulders and hips and push the floor away."
    ),

    // Upper B
    "pulldown": ExerciseGuide(
        steps: [
            "Set the thigh pad so your legs are locked in. Grab the bar a bit wider than your shoulders.",
            "Sit tall and lean back very slightly.",
            "Pull the bar to your upper chest, driving your elbows down toward your back pockets.",
            "Let the bar rise slowly until your arms are straight."
        ],
        muscles: "Lats, upper back, biceps",
        tip: "Pulling behind your neck or leaning far back. Pull to the front, chest up."
    ),
    "dbohp": ExerciseGuide(
        steps: [
            "Set a bench upright and sit with your back against it.",
            "Hold the dumbbells at shoulder height, palms forward or slightly facing in.",
            "Press up until your arms are straight overhead.",
            "Lower slowly back to shoulder height."
        ],
        muscles: "Shoulders, triceps",
        tip: "Arching your back off the bench. Brace your abs and keep your back on the pad."
    ),
    "chestpress": ExerciseGuide(
        steps: [
            "Adjust the seat so the handles line up with the middle of your chest.",
            "Sit back with your shoulder blades against the pad.",
            "Press the handles forward until your arms are straight, without locking your elbows.",
            "Return slowly until you feel a stretch in your chest."
        ],
        muscles: "Chest, front shoulders, triceps",
        tip: "Shoulders rolling forward at the end. Keep your back on the pad."
    ),
    "csrow": ExerciseGuide(
        steps: [
            "Lie face down on an incline bench or the machine pad, chest supported.",
            "Hold the dumbbells or handles with arms hanging straight.",
            "Row your elbows back and squeeze your shoulder blades together.",
            "Lower slowly until your arms are straight."
        ],
        muscles: "Upper back, lats, rear shoulders",
        tip: "Lifting your chest off the pad. The pad is there so only your arms and back move."
    ),
    "latraise": ExerciseGuide(
        steps: [
            "Stand with light dumbbells at your sides, a slight bend in your elbows.",
            "Lean forward a little.",
            "Raise the weights out to the sides until your arms are level with your shoulders.",
            "Lower slowly over about 2 seconds."
        ],
        muscles: "Side shoulders",
        tip: "Shrugging and swinging. Use light weights and lead with your elbows."
    ),
    "hammer": ExerciseGuide(
        steps: [
            "Stand with a dumbbell in each hand, palms facing your body.",
            "Keep your elbows at your sides.",
            "Curl the weights up, keeping your palms facing in the whole time.",
            "Lower slowly until your arms are straight."
        ],
        muscles: "Biceps, forearms",
        tip: "Swinging your body. Keep your upper arms still."
    ),
    "ohext": ExerciseGuide(
        steps: [
            "Sit on a bench with back support and hold one dumbbell with both hands under the top end.",
            "Press it straight overhead.",
            "Lower it behind your head by bending only your elbows, keeping them pointing forward.",
            "Straighten your arms to lift it back up."
        ],
        muscles: "Triceps",
        tip: "Elbows flaring wide. Keep them close to your head."
    ),

    // Mobility
    "hipflexor": ExerciseGuide(
        steps: [
            "Kneel on one knee on a mat, the other foot flat in front with the knee bent 90°.",
            "Tuck your hips under and squeeze the glute of the back leg.",
            "Shift forward slightly until you feel a stretch at the front of the back hip.",
            "Hold for 30 to 45 seconds, breathing slowly, then switch sides."
        ],
        muscles: "Hip flexors, front of the thigh",
        tip: "Arching your lower back. Tucking your hips gives a better stretch."
    ),
    "hamstring": ExerciseGuide(
        steps: [
            "Lie on your back and loop a towel or strap around one foot.",
            "Raise that leg with the knee almost straight, keeping the other leg flat.",
            "Gently pull until you feel a stretch behind the thigh.",
            "Hold for 30 to 45 seconds, then switch sides."
        ],
        muscles: "Hamstrings",
        tip: "Pulling too hard. A mild stretch you can breathe through is enough."
    ),
    "tspine": ExerciseGuide(
        steps: [
            "Get on your hands and knees, then sit your hips back a little toward your heels.",
            "Place one hand behind your head.",
            "Rotate that elbow down toward the opposite wrist, then up toward the ceiling, following it with your eyes.",
            "Do 8 to 10 slow reps, then switch sides."
        ],
        muscles: "Upper back, spine mobility",
        tip: "Twisting from the lower back. Keep your hips still and turn from the upper back."
    ),
    "childpose": ExerciseGuide(
        steps: [
            "Kneel with your big toes together and knees apart.",
            "Sit your hips back toward your heels.",
            "Walk your hands forward and rest your forehead on the floor.",
            "Breathe slowly into your back for 45 to 60 seconds."
        ],
        muscles: "Lower back, hips, lats",
        tip: nil
    ),
    // Added for the training builder
    "bbsquat": ExerciseGuide(
        steps: [
            "Set the safety bars (or pins) in the rack just below your lowest squat before the first set.",
            "Put the bar across your upper back, not on your neck, and step back with feet a little wider than your shoulders.",
            "Take a big breath, brace your core and sit down between your heels with your chest up.",
            "Go as low as you can with a flat back, then drive through your whole foot to stand."
        ],
        muscles: "Quads, glutes, lower back, core",
        tip: "Knees caving in or heels lifting. Push your knees out in line with your toes and keep your whole foot on the floor."
    ),
    "bbbench": ExerciseGuide(
        steps: [
            "Set the safety bars (or pins) just below your chest height before the first set.",
            "Lie with your eyes under the bar, feet flat on the floor, and grip a little wider than your shoulders.",
            "Lift the bar off, lower it to the middle of your chest with your elbows about 45° from your body.",
            "Press it back up over your shoulders. Rack the bar before you sit up."
        ],
        muscles: "Chest, front shoulders, triceps",
        tip: "Bouncing the bar off your chest. Touch lightly, pause for a beat, then press."
    ),
    "bbohp": ExerciseGuide(
        steps: [
            "Set the bar at upper chest height and grip it just outside your shoulders.",
            "Lift it off and stand with feet hip-width apart, squeezing your glutes and bracing your core.",
            "Press the bar straight up, moving your head back slightly so it clears your face.",
            "Finish with the bar over your mid-foot and your head through, then lower to your upper chest."
        ],
        muscles: "Shoulders, triceps, upper chest, core",
        tip: "Leaning back and arching your lower back. Squeeze your glutes and keep your ribs down."
    ),
    "bbrdl": ExerciseGuide(
        steps: [
            "Stand tall holding the bar in front of your thighs, hands just outside your legs.",
            "Soften your knees, then push your hips back as the bar slides down your thighs.",
            "Lower until you feel a strong hamstring stretch, usually around the knee, keeping your back flat.",
            "Squeeze your glutes to bring your hips forward and stand up."
        ],
        muscles: "Hamstrings, glutes, lower back",
        tip: "Rounding your back or letting the bar drift away from you. Keep the bar close and stop where your back would bend."
    ),
    "bwsquat": ExerciseGuide(
        steps: [
            "Stand with feet a little wider than your shoulders, toes turned out slightly.",
            "Hold your arms out in front of you for balance.",
            "Sit down between your heels, keeping your chest up.",
            "Go as low as you can with a flat back, then drive through your whole foot to stand."
        ],
        muscles: "Quads, glutes, core",
        tip: "Heels lifting off the floor. Keep your weight over the middle of your foot."
    ),
    "splitsq": ExerciseGuide(
        steps: [
            "Take a long step forward and stand with your feet hip-width apart, front foot flat and back heel lifted.",
            "Start with no weight. Add a dumbbell in each hand once it feels steady.",
            "Lower straight down until your back knee almost touches the floor.",
            "Push through the front foot to stand. Finish all reps on one side, then switch."
        ],
        muscles: "Quads, glutes",
        tip: "Leaning forward or letting the front knee cave in. Stay tall and keep the knee in line with your toes."
    ),
    "bss": ExerciseGuide(
        steps: [
            "Stand about two steps in front of a bench and rest the top of one foot on it behind you.",
            "Hold a dumbbell in each hand at your sides, or start with no weight.",
            "Lower straight down until your front thigh is about level with the floor.",
            "Push through the front heel to stand. Finish all reps on one side, then switch."
        ],
        muscles: "Quads, glutes",
        tip: "Standing too close to the bench. Step far enough out that your front shin stays fairly upright."
    ),
    "bwlunge": ExerciseGuide(
        steps: [
            "Stand tall with your hands on your hips or out in front.",
            "Step one foot back and lower until both knees are bent about 90°.",
            "Keep most of your weight on the front heel.",
            "Push through the front foot to bring the back leg forward. Finish all reps on one side, then switch."
        ],
        muscles: "Quads, glutes",
        tip: "Stepping too short. Take a long enough step that your front shin stays fairly upright."
    ),
    "bwgm": ExerciseGuide(
        steps: [
            "Stand with feet hip-width apart and your hands behind your head.",
            "Soften your knees and push your hips back, keeping your back flat.",
            "Lower your chest until you feel a stretch in the back of your legs.",
            "Squeeze your glutes to bring your hips forward and stand tall."
        ],
        muscles: "Hamstrings, glutes, lower back",
        tip: "Rounding your back. Keep your chest proud and stop where your back would start to bend."
    ),
    "slrdl": ExerciseGuide(
        steps: [
            "Stand on one leg with a soft knee. Start with no weight, and hold a dumbbell once it feels steady.",
            "Push your hips back and reach toward the floor as your other leg lifts behind you.",
            "Keep your back flat and your hips square to the floor until you feel a stretch in your hamstring.",
            "Squeeze your glute to stand tall. Finish all reps on one side, then switch."
        ],
        muscles: "Hamstrings, glutes, balance",
        tip: "Twisting your hips open. Keep both hip bones pointing at the floor."
    ),
    "glutebridge": ExerciseGuide(
        steps: [
            "Lie on your back with knees bent and feet flat on the floor, hip-width apart.",
            "Press through your heels and lift your hips until your body makes a straight line from shoulders to knees.",
            "Squeeze your glutes hard at the top for a second.",
            "Lower slowly and repeat."
        ],
        muscles: "Glutes, hamstrings",
        tip: "Arching your lower back at the top. Tuck your ribs down and squeeze your glutes to lift."
    ),
    "slbridge": ExerciseGuide(
        steps: [
            "Lie on your back with knees bent and feet flat. Lift one foot off the floor and hold that knee toward your chest.",
            "Press through the heel of the other foot and lift your hips.",
            "Keep your hips level and squeeze your glute at the top.",
            "Lower slowly. Finish all reps on one side, then switch."
        ],
        muscles: "Glutes, hamstrings",
        tip: "Letting one hip drop. Keep your hips level as you lift."
    ),
    "wallsit": ExerciseGuide(
        steps: [
            "Stand with your back against a wall and walk your feet out about two feet.",
            "Slide down until your knees are bent about 90°, thighs level with the floor.",
            "Keep your back flat on the wall and your weight through your heels.",
            "Hold for the time shown, then slide back up."
        ],
        muscles: "Quads, glutes",
        tip: "Letting your knees drift past your toes or resting your hands on your thighs. Keep your hands off your legs and your knees over your ankles."
    ),
    "pushup": ExerciseGuide(
        steps: [
            "Place your hands on the floor a little wider than your shoulders, body in one straight line from head to heels.",
            "Brace your core and squeeze your glutes.",
            "Lower your chest toward the floor with your elbows about 45° from your body.",
            "Press the floor away until your arms are straight."
        ],
        muscles: "Chest, front shoulders, triceps, core",
        tip: "Sagging hips or flared elbows. Keep your body straight and tuck your elbows in."
    ),
    "inclinepu": ExerciseGuide(
        steps: [
            "Place your hands on a sturdy bench or step, a little wider than your shoulders.",
            "Walk your feet back until your body is in one straight line from head to heels.",
            "Lower your chest to the edge of the bench, keeping your elbows about 45° from your body.",
            "Press back up until your arms are straight."
        ],
        muscles: "Chest, front shoulders, triceps",
        tip: "Sagging hips. Squeeze your glutes and brace your core so your body stays straight."
    ),
    "invrow": ExerciseGuide(
        steps: [
            "Set a bar at about hip height, or lie under a sturdy table, and take an overhand grip at shoulder width.",
            "Hang with your body straight and heels on the floor, arms fully extended.",
            "Pull your chest up toward the bar, squeezing your shoulder blades together.",
            "Lower yourself slowly until your arms are straight."
        ],
        muscles: "Back, rear shoulders, biceps",
        tip: "Letting your hips sag. Squeeze your glutes and keep your body in one line."
    ),
    "fevrow": ExerciseGuide(
        steps: [
            "Set a bar at about hip height, or lie under a sturdy table, and take an overhand grip at shoulder width.",
            "Put your heels up on a chair or bench so your body is level with the floor.",
            "Pull your chest up toward the bar, squeezing your shoulder blades together.",
            "Lower yourself slowly until your arms are straight."
        ],
        muscles: "Back, rear shoulders, biceps",
        tip: "Letting your hips sag. Squeeze your glutes and keep your body in one line."
    ),
    "widerow": ExerciseGuide(
        steps: [
            "Set a bar at about hip height, or lie under a sturdy table, and take an overhand grip wider than your shoulders.",
            "Hang with your body straight and heels on the floor, arms fully extended.",
            "Pull your chest up toward the bar with your elbows out to the sides, squeezing your shoulder blades together.",
            "Lower yourself slowly until your arms are straight."
        ],
        muscles: "Rear shoulders, upper back",
        tip: "Shrugging your shoulders toward your ears. Keep them down and pull with your elbows."
    ),
    "uhrow": ExerciseGuide(
        steps: [
            "Set a bar at about hip height, or lie under a sturdy table, and take an underhand grip with your palms facing you.",
            "Hang with your body straight and heels on the floor, arms fully extended.",
            "Pull your chest up toward the bar, keeping your elbows close to your sides.",
            "Lower yourself slowly until your arms are straight."
        ],
        muscles: "Biceps, back",
        tip: "Using only your arms. Start each rep by squeezing your shoulder blades together."
    ),
    "pikepu": ExerciseGuide(
        steps: [
            "Start on your hands and feet with your hips high, so your body makes an upside-down V.",
            "Keep your legs as straight as you can and your hands a little wider than your shoulders.",
            "Bend your elbows and lower the top of your head toward the floor between your hands.",
            "Press back up until your arms are straight."
        ],
        muscles: "Shoulders, triceps",
        tip: "Flaring your elbows wide. Keep them about 45° from your body."
    ),
    "superman": ExerciseGuide(
        steps: [
            "Lie face down on the floor with your arms stretched out overhead.",
            "Lift your chest and arms off the floor, keeping your neck long.",
            "Pull your elbows down toward your ribs while squeezing your shoulder blades together.",
            "Reach your arms back out overhead, then lower to the floor."
        ],
        muscles: "Upper back, lower back, rear shoulders",
        tip: "Craning your neck up. Keep your eyes on the floor and your neck in line with your spine."
    ),
    "dbpullover": ExerciseGuide(
        steps: [
            "Lie on your back on a bench with your head at one end, holding one dumbbell upright with both hands over your chest.",
            "Keep a slight bend in your elbows.",
            "Lower the weight back over your head in a smooth arc until you feel a stretch in your lats.",
            "Pull it back over your chest, keeping your ribs down."
        ],
        muscles: "Lats, chest",
        tip: "Arching your back as the weight goes back. Keep your ribs down and use a lighter weight."
    ),
    "dbrevfly": ExerciseGuide(
        steps: [
            "Hold a light dumbbell in each hand and hinge forward at your hips with a flat back.",
            "Let the dumbbells hang under your chest with a slight bend in your elbows.",
            "Raise the dumbbells out to the sides until your arms are about level with your back.",
            "Lower them slowly."
        ],
        muscles: "Rear shoulders, upper back",
        tip: "Swinging the weights up with your body. Use a lighter weight and keep your torso still."
    ),
    "machrevfly": ExerciseGuide(
        steps: [
            "Adjust the seat so the handles are at shoulder height, and sit facing the pad with your chest against it.",
            "Take the handles with your arms out in front and a slight bend in your elbows.",
            "Sweep the handles out and back in a wide arc, squeezing your shoulder blades together.",
            "Return slowly to the start."
        ],
        muscles: "Rear shoulders, upper back",
        tip: "Shrugging and pulling with your arms bent. Keep your shoulders down and lead with your elbows."
    ),
    "bwlatraise": ExerciseGuide(
        steps: [
            "Stand tall with your arms at your sides and your core braced.",
            "Raise both arms out to the sides, keeping a slight bend in your elbows.",
            "Stop when your hands are about shoulder height.",
            "Lower slowly and repeat."
        ],
        muscles: "Side shoulders",
        tip: "Shrugging your shoulders up. Keep them down and lift with your elbows."
    ),
    "cablelat": ExerciseGuide(
        steps: [
            "Set the cable handle low and stand side-on to the machine, holding the handle with the hand farthest from it.",
            "Keep a slight bend in your elbow.",
            "Raise your arm out to the side until your hand is about shoulder height.",
            "Lower slowly. Finish all reps on one side, then switch."
        ],
        muscles: "Side shoulders",
        tip: "Swinging your body to lift the handle. Stand still and use a lighter weight if you need to."
    ),
    "diamondpu": ExerciseGuide(
        steps: [
            "Start in a push-up position with your hands close together under your chest, thumbs and index fingers forming a diamond.",
            "Keep your body in one straight line from head to heels.",
            "Lower your chest toward your hands, keeping your elbows close to your sides.",
            "Press back up until your arms are straight."
        ],
        muscles: "Triceps, chest, front shoulders",
        tip: "Letting your elbows flare out. Keep them tucked in. Drop to your knees if you need to."
    ),
    "benchdip": ExerciseGuide(
        steps: [
            "Sit on the edge of a bench or sturdy chair and put your hands beside your hips, gripping the edge.",
            "Slide your hips off the front and walk your feet out, with your knees bent or legs straight.",
            "Bend your elbows and lower yourself until your upper arms are level with the floor.",
            "Press back up until your arms are straight."
        ],
        muscles: "Triceps, front shoulders",
        tip: "Dropping too low or drifting away from the bench. Stop when your upper arms are level and keep your back close to the bench."
    ),
    "cablecurl": ExerciseGuide(
        steps: [
            "Set the cable low with a straight or curved bar and stand facing the machine.",
            "Hold the bar with your palms up and your elbows by your sides.",
            "Curl the bar up toward your shoulders without moving your elbows.",
            "Lower it slowly until your arms are straight."
        ],
        muscles: "Biceps",
        tip: "Swinging your body to lift the bar. Keep your elbows pinned to your sides."
    ),
    "machrow": ExerciseGuide(
        steps: [
            "Adjust the seat so the handles are level with your chest, and rest your chest against the pad.",
            "Take the handles with your arms straight.",
            "Pull the handles back by driving your elbows behind you, squeezing your shoulder blades together.",
            "Let the handles return slowly until your arms are straight."
        ],
        muscles: "Lats, upper back, biceps",
        tip: "Shrugging and pulling with your hands. Lead with your elbows and keep your shoulders down."
    ),
    "plank": ExerciseGuide(
        steps: [
            "Lie face down and prop yourself on your forearms, elbows under your shoulders.",
            "Lift your hips so your body makes a straight line from head to heels.",
            "Squeeze your glutes and brace your core, and look at the floor.",
            "Hold for the time shown, breathing steadily."
        ],
        muscles: "Core, shoulders, glutes",
        tip: "Sagging or piking your hips. Keep your body in one straight line."
    ),
    "birddog": ExerciseGuide(
        steps: [
            "Start on your hands and knees, hands under your shoulders and knees under your hips.",
            "Keep your back flat and your core braced.",
            "Reach one arm forward and the opposite leg back until they are level with your body.",
            "Return slowly and switch sides."
        ],
        muscles: "Core, lower back, glutes",
        tip: "Twisting or arching your back. Keep your hips and shoulders square to the floor."
    ),
    "pallof": ExerciseGuide(
        steps: [
            "Set a cable at chest height and stand side-on to it, holding the handle at your chest with both hands.",
            "Step away until there is tension, feet hip-width apart.",
            "Press the handle straight out in front of you without letting your body turn.",
            "Bring it back to your chest. Finish all reps on one side, then switch."
        ],
        muscles: "Core, obliques",
        tip: "Letting the cable twist your body. Stay square and use a lighter weight if you turn."
    )
]

// MARK: Demo link

// A YouTube search rather than one fixed video, so the link never goes dead.
func demoSearchURL(for name: String) -> URL? {
    var comps = URLComponents()
    comps.scheme = "https"
    comps.host = "www.youtube.com"
    comps.path = "/results"
    comps.queryItems = [URLQueryItem(name: "search_query", value: "\(name) proper form")]
    return comps.url
}

// MARK: Views

struct ExerciseGuideSheet: View {
    @Environment(\.openURL) private var openURL
    let name: String
    let guide: ExerciseGuide
    let visual: RepDBVisual?

    init(name: String, guide: ExerciseGuide, visual: RepDBVisual?) {
        self.name = name
        self.guide = guide
        self.visual = visual
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(name)
                    .font(.system(size: 28, weight: .heavy))
                    .fontWidth(.condensed)
                    .padding(.top, 24)

                if let visual {
                    ExerciseIllustration(name: name, visual: visual)
                }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(guide.steps.enumerated()), id: \.offset) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(item.offset + 1)")
                                .font(.subheadline.bold())
                                .foregroundStyle(TabTheme.training.accentText.color)
                                .frame(width: 18, alignment: .leading)
                            Text(item.element)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Text("Works: \(guide.muscles)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText.color)

                if let tip = guide.tip {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Common mistake").font(.subheadline.weight(.semibold))
                        Text(tip).font(.subheadline)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.inset.color))
                }

                if let url = demoSearchURL(for: name) {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Watch a demo", systemImage: "play.rectangle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(TabTheme.training.onHeader.color)
                            .background(RoundedRectangle(cornerRadius: 12).fill(TabTheme.training.headerGradient))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens a YouTube search")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .foregroundStyle(Theme.text.color)
        .presentationBackground(Theme.card.color)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// The ⓘ button that opens a guide. Shows nothing when there’s no guide for the id.
struct GuideButton: View {
    let id: String
    let name: String
    @State private var shown = false

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    var body: some View {
        if let guide = exerciseGuides[id] {
            Button {
                shown = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.body)
                    .foregroundStyle(TabTheme.training.accentText.color)
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("How to do \(name)")
            .sheet(isPresented: $shown) {
                ExerciseGuideSheet(name: name, guide: guide, visual: exerciseVisuals[id])
            }
        }
    }
}
