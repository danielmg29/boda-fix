// A tiny state machine helper, borrowed from the Elm Architecture. Each flow (sign-in,
// sync) owns its own sealed states and events; the helper is shared.
typedef Transition<S, E> = S? Function(S state, E event);

class Machine<S, E> {
  const Machine(this.initial, this.transition);

  final S initial;
  final Transition<S, E> transition;

  /// Unknown transitions are ignored, never thrown: the state stays as it was.
  S next(S state, E event) => transition(state, event) ?? state;
}
