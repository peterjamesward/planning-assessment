// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PlanningAssessment",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "AssessmentCore", targets: ["AssessmentCore"]),
        .executable(name: "PlanningAssessment", targets: ["PlanningAssessment"])
    ],
    targets: [
        .target(name: "AssessmentCore"),
        .executableTarget(name: "PlanningAssessment", dependencies: ["AssessmentCore"]),
        .testTarget(name: "AssessmentCoreTests", dependencies: ["AssessmentCore"]),
        .testTarget(name: "PlanningAssessmentUITests", dependencies: ["PlanningAssessment", "AssessmentCore"])
    ]
)
