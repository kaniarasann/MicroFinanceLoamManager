import 'dart:async';
import 'dart:developer' as developer;

/// Delay before re-attach attempt number `attempt` (0-based).
typedef ListenerBackoff = Duration Function(int attempt);

/// Wraps a live listener (a Firestore `snapshots()` stream) so that a
/// listener error does not leave it dead.
///
/// On an error (PERMISSION_DENIED because a just-written company is not on
/// the server yet, or any other transient failure) the failed listener is
/// cancelled and [attach] is called again after `backoff(attempt)`. The
/// last good value stays with the consumer meanwhile: the error is not
/// forwarded.
///
/// Bounded: after [maxAttempts] consecutive failures the last error is
/// forwarded and the stream closes. Failures count as consecutive unless
/// the listener stayed up for at least [stableAfter] before failing (a
/// cache emission followed by a server denial is NOT recovery). A genuine
/// removal is decided elsewhere (the member-doc monitor switches the active
/// company away, which cancels this stream).
///
/// A source that completes without an error simply completes the output
/// (Firestore listeners never do that).
Stream<T> resilientStream<T>({
  required Stream<T> Function() attach,
  required ListenerBackoff backoff,
  String label = 'listener',
  int maxAttempts = 12,
  Duration stableAfter = const Duration(minutes: 1),
  Stopwatch Function() stopwatch = Stopwatch.new,
}) {
  late final StreamController<T> out;
  StreamSubscription<T>? sub;
  Timer? retry;
  var attempt = 0;
  var generation = 0;
  var finished = false;
  Stopwatch? alive;

  void stop() {
    finished = true;
    retry?.cancel();
    retry = null;
    final s = sub;
    sub = null;
    unawaited(s?.cancel());
  }

  late void Function() listen;

  void onError(int gen, Object e, StackTrace st) {
    if (finished || gen != generation) return;
    final s = sub;
    sub = null;
    unawaited(s?.cancel());
    if ((alive?.elapsed ?? Duration.zero) >= stableAfter) attempt = 0;
    if (attempt >= maxAttempts) {
      developer.log('$label gave up', name: 'sync', error: e);
      out
        ..addError(e, st)
        ..close();
      stop();
      return;
    }
    final delay = backoff(attempt++);
    developer.log(
      '$label failed, re-attaching in ${delay.inSeconds}s',
      name: 'sync',
      error: e,
    );
    retry = Timer(delay, () {
      retry = null;
      listen();
    });
  }

  listen = () {
    if (finished) return;
    final gen = ++generation;
    alive = stopwatch()..start();
    sub = attach().listen(
      (T v) {
        if (!finished && gen == generation) out.add(v);
      },
      onError: (Object e, StackTrace st) => onError(gen, e, st),
      onDone: () {
        if (finished || gen != generation || sub == null) return;
        unawaited(out.close());
        stop();
      },
      cancelOnError: false,
    );
  };

  out = StreamController<T>(onListen: () => listen(), onCancel: stop);
  return out.stream;
}

/// A stream that never emits: the consumer stays loading (used while a
/// listener must not be attached yet).
Stream<T> neverStream<T>() => Stream<T>.multi((_) {});
