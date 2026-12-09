import Foundation
import RiveRuntime
import StikkiCore

/// One way to drive look, hover, click, and mood. Legacy state-machine inputs and
/// View Model properties are the two shapes a `.riv` is allowed to use.
protocol RiveControls: AnyObject {
    func setLook(_ look: LookVector)
    func setHover(_ hovering: Bool)
    func setMood(_ mood: Mood)
    func click()
}

/// Picks the control mode after the artboard `Sticker` and state machine `Life` are already set.
/// `enableAutoBind` binds the artboard's default View Model instance to that state machine and
/// hands back the same instance. Properties are written on that instance so range mappers stay live.
func makeRiveControls(for viewModel: RiveViewModel) -> RiveControls {
    let sink = ViewModelBindSink()
    viewModel.riveModel?.enableAutoBind { instance in
        sink.adopt(instance)
    }
    if let props = sink.props {
        return props
    }
    return LegacyInputs(viewModel: viewModel)
}

/// Classic `lookX` / `lookY` / `hover` / `click` / `mood` inputs. Built-in `Dot.riv` uses this path.
final class LegacyInputs: RiveControls {
    private let viewModel: RiveViewModel

    init(viewModel: RiveViewModel) {
        self.viewModel = viewModel
    }

    func setLook(_ look: LookVector) {
        viewModel.setInput("lookX", value: look.x)
        viewModel.setInput("lookY", value: look.y)
    }

    func setHover(_ hovering: Bool) {
        viewModel.setInput("hover", value: hovering)
    }

    func setMood(_ mood: Mood) {
        viewModel.setInput("mood", value: Double(mood.rawValue))
    }

    func click() {
        // `triggerInput` is a deprecated wrapper. Its body is `getTrigger` + `fire` + `play`.
        // Rive 6.30+ also deprecates `getTrigger`/`fire`; a legacy file such as Dot.riv has no
        // View Model trigger, so this is the remaining way to pulse the click input.
        if let trigger = viewModel.riveModel?.stateMachine?.getTrigger("click") {
            trigger.fire()
        }
        viewModel.play()
    }
}

/// View Model properties on the instance `enableAutoBind` just bound. A second instance would not move the pupils.
final class ViewModelProps: RiveControls {
    private var channels: Channels

    fileprivate init(channels: Channels) {
        self.channels = channels
    }

    @discardableResult
    fileprivate func adopt(_ instance: RiveDataBindingViewModel.Instance) -> Bool {
        guard let channels = Channels(instance) else { return false }
        self.channels = channels
        return true
    }

    func setLook(_ look: LookVector) {
        channels.lookX.value = Float(look.x)
        channels.lookY.value = Float(look.y)
    }

    func setHover(_ hovering: Bool) {
        channels.hover.value = hovering
    }

    func setMood(_ mood: Mood) {
        channels.mood.value = Float(mood.rawValue)
    }

    func click() {
        channels.click.trigger()
    }

    fileprivate struct Channels {
        let instance: RiveDataBindingViewModel.Instance
        let lookX: RiveDataBindingViewModel.Instance.NumberProperty
        let lookY: RiveDataBindingViewModel.Instance.NumberProperty
        let hover: RiveDataBindingViewModel.Instance.BooleanProperty
        let mood: RiveDataBindingViewModel.Instance.NumberProperty
        let click: RiveDataBindingViewModel.Instance.TriggerProperty

        init?(_ instance: RiveDataBindingViewModel.Instance) {
            guard
                let lookX = instance.numberProperty(fromPath: "lookX"),
                let lookY = instance.numberProperty(fromPath: "lookY"),
                let hover = instance.booleanProperty(fromPath: "hover"),
                let mood = instance.numberProperty(fromPath: "mood"),
                let click = instance.triggerProperty(fromPath: "click")
            else { return nil }
            self.instance = instance
            self.lookX = lookX
            self.lookY = lookY
            self.hover = hover
            self.mood = mood
            self.click = click
        }
    }
}

/// Retains the auto-bind callback's instance. The model keeps the callback, so a later rebind updates the same controls.
private final class ViewModelBindSink {
    private(set) var props: ViewModelProps?

    func adopt(_ instance: RiveDataBindingViewModel.Instance) {
        if let props {
            _ = props.adopt(instance)
        } else if let channels = ViewModelProps.Channels(instance) {
            props = ViewModelProps(channels: channels)
        }
    }
}
