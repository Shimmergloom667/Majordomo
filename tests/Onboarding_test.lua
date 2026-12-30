-- Verifies Onboarding tour state machine, version gating, step clamping, and combat protection.

local WowMock = require("tests.helpers.wow_mock")

local env = WowMock.New({ locale = "enUS" })
env:LoadFile("Locale.lua")
env:LoadFile("Core/Onboarding.lua")

local Onboarding = env.ns.Onboarding
local db = env.ns.db

assert(Onboarding.GetStepCount() == 5, "Onboarding tour should have 5 steps")
assert(Onboarding.GetCurrentStep() == 1, "Initial step should be 1")

-- Auto-open gating by lastSeenTourVersion and combat
db.lastSeenTourVersion = 0
assert(Onboarding.ShouldAutoOpen(db) == true, "Unseen tour version must allow auto-open")

env.inCombat = true
assert(Onboarding.ShouldAutoOpen(db) == false, "Auto-open must never trigger during combat")
assert(Onboarding.Open(1) == false, "Manual Open must be blocked during combat")
env.inCombat = false

-- Step clamping
Onboarding.SetStep(0)
assert(Onboarding.GetCurrentStep() == 1, "Step below 1 must clamp to 1")
Onboarding.SetStep(99)
assert(Onboarding.GetCurrentStep() == 5, "Step above max must clamp to 5")
Onboarding.SetStep(3)
assert(Onboarding.GetCurrentStep() == 3, "Step 3 should be stored")

-- MarkCompleted persists version & prevents future auto-open
Onboarding.MarkCompleted(db)
assert(db.lastSeenTourVersion == Onboarding.TOUR_VERSION, "MarkCompleted must persist TOUR_VERSION")
assert(db.onboardingCompleted == true, "MarkCompleted must set onboardingCompleted")
assert(Onboarding.ShouldAutoOpen(db) == false, "Completed tour must not auto-open again")

print("Onboarding tests passed")
