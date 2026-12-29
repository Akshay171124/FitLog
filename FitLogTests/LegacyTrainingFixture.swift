import Foundation
@testable import FitLog

/// Today's four lift sessions, copied verbatim from the former `sessionList` in `FitLog/Plan.swift`: the reference the
/// training builder must reproduce for the owner-like answers. Never edit it to make a test pass.
enum LegacyTraining {
    static let sessions: [TrainingSession] = [
        TrainingSession(key: "lowerA", name: "Lower A: squat focus", kind: .lift, exercises: [
            Exercise(id: "gsq", name: "Goblet squat", sets: 3, reps: "8-10", rest: "Rest 2 min"),
            Exercise(id: "drdl", name: "Dumbbell Romanian deadlift", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "rlunge", name: "Reverse lunge", sets: 2, reps: "8 each leg", rest: "Rest 90 sec"),
            Exercise(id: "lcurl", name: "Leg curl machine", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
            Exercise(id: "calf", name: "Standing calf raise", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
            Exercise(id: "deadbug", name: "Dead bug", sets: 3, reps: "8 each side", rest: "Rest 45 sec", load: false)
        ]),
        TrainingSession(key: "upperA", name: "Upper A: horizontal push and pull", kind: .lift, exercises: [
            Exercise(id: "dbbench", name: "Dumbbell bench press", sets: 3, reps: "8-10", rest: "Rest 2 min"),
            Exercise(id: "cablerow", name: "Seated cable row", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "incdb", name: "Incline dumbbell press", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "dbrow", name: "One-arm dumbbell row", sets: 2, reps: "10 each", rest: "Rest 60 sec"),
            Exercise(id: "facepull", name: "Cable face pull", sets: 2, reps: "15", rest: "Rest 60 sec"),
            Exercise(id: "pushdown", name: "Triceps pushdown", sets: 2, reps: "12", rest: "Superset with the curl"),
            Exercise(id: "dbcurl", name: "Dumbbell curl", sets: 2, reps: "12", rest: "Rest 60 sec after both")
        ]),
        TrainingSession(key: "lowerB", name: "Lower B: hip and glute focus", kind: .lift, exercises: [
            Exercise(id: "legpress", name: "Leg press", sets: 3, reps: "10-12", rest: "Rest 2 min"),
            Exercise(id: "hipthrust", name: "Hip thrust", sets: 3, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "backext", name: "45° back extension", sets: 3, reps: "12", rest: "Rest 90 sec"),
            Exercise(id: "stepup", name: "Dumbbell step-up", sets: 2, reps: "10 each leg", rest: "Rest 90 sec"),
            Exercise(id: "legext", name: "Leg extension", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
            Exercise(id: "sideplank", name: "Side plank", sets: 3, reps: "20-30 sec each side", rest: "Rest 45 sec", load: false, timed: true)
        ]),
        TrainingSession(key: "upperB", name: "Upper B: vertical push and pull", kind: .lift, exercises: [
            Exercise(id: "pulldown", name: "Lat pulldown", sets: 3, reps: "8-10", rest: "Rest 2 min"),
            Exercise(id: "dbohp", name: "Seated dumbbell shoulder press", sets: 3, reps: "8-10", rest: "Rest 2 min"),
            Exercise(id: "chestpress", name: "Machine chest press", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "csrow", name: "Chest-supported row", sets: 2, reps: "10-12", rest: "Rest 90 sec"),
            Exercise(id: "latraise", name: "Dumbbell lateral raise", sets: 2, reps: "12-15", rest: "Rest 60 sec"),
            Exercise(id: "hammer", name: "Hammer curl", sets: 2, reps: "12", rest: "Superset with the extension"),
            Exercise(id: "ohext", name: "Overhead dumbbell triceps extension", sets: 2, reps: "12", rest: "Rest 60 sec after both")
        ])
    ]

    /// Today's week, Monday first (the former `weekdayPlan` in Plan.swift started on Sunday).
    static let weekMondayFirst = ["lowerA", "upperA", "walk", "lowerB", "upperB", "cardio", "rest"]
}
