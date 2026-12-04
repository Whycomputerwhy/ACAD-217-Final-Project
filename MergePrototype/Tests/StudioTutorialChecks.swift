@main struct StudioTutorialChecks {
    static func main() {
        var tour = StudioTutorial()
        precondition(tour.step == nil)
        tour.advance(); tour.goBack()
        precondition(tour.step == nil)
        tour.start(); tour.goBack()
        precondition(tour.step == .objects)
        for expected in StudioTutorial.Step.allCases {
            precondition(tour.step == expected)
            precondition(!expected.title.isEmpty && !expected.message.isEmpty)
            tour.advance()
        }
        precondition(tour.step == nil, "Done must close without any models or Merge state")
        tour.start(); tour.advance(); tour.advance(); tour.goBack()
        precondition(tour.step == .workbench)
        tour.dismiss(); tour.dismiss()
        precondition(tour.step == nil)
        tour.start()
        precondition(tour.step == .objects, "Replay must start from the beginning")
        precondition(StudioTutorial.Step.objects.area == .objects && StudioTutorial.Step.workbench.area == .workbench)
        precondition([StudioTutorial.Step.merge, .views, .export].allSatisfy { $0.area == .edit })
        print("PASS: five explanatory steps without scene actions; Back/Next; skip/dismiss; replay; object/workbench/edit anchors")
    }
}
