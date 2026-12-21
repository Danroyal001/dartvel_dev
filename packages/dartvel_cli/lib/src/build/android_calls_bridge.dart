/// One-to-one audio calls for `DV.Calls`, as Java the build writes into the
/// generated Android project.
///
/// WebRTC on Android is a Java API made of observers called on WebRTC's own
/// threads. Implementing those from Dart over JNI is the part of JNI hardest
/// to get right, so the work is done here, in Java that `javac` checks when
/// Gradle builds, and Dart reaches it through three static methods: `start`
/// an operation, `poll` for its answer, and `drainStates` for the
/// connection's changes since the last drain -- the shape the billing and
/// capture bridges use, for the same reason.
///
/// Written only when `pubspec.yaml` declares `dartvel.calls`. An application
/// that makes no calls gets no WebRTC library (about 11 MB per ABI) and no
/// microphone permission on its store listing.
library dartvel_cli.build.android_calls_bridge;

import 'package:dartvel_core/dartvel.dart' show dvAndroidCallsBridgeClass, dvAndroidWebrtcLibrary;

/// Where the bridge is written, relative to the project root.
const String dvAndroidCallsBridgePath = 'android/app/src/main/java/$dvAndroidCallsBridgeClass.java';

/// Whether [dartvelSection] (the pubspec's `dartvel:` map) declares calls:
/// `true`, or a map of settings that does not say `enabled: false`.
bool dvCallsDeclared(Object? dartvelSection) {
  if (dartvelSection is! Map) return false;
  final Object? calls = dartvelSection['calls'];
  if (calls == true) return true;
  return calls is Map && calls['enabled'] != false;
}

const String _gradleStart = '// dartvel.calls: start';
const String _gradleEnd = '// dartvel.calls: end';

/// [gradle] (the app module's build script) with the WebRTC dependency when
/// [include], and without it otherwise. A marked block of its own, so a
/// later build finds it and takes it back out exactly.
String dvAndroidGradleWithCalls(String gradle, {required bool include, required bool kotlinScript}) {
  final String stripped = _strip(gradle, _gradleStart, _gradleEnd);
  if (!include) return stripped;
  final String dependency =
      kotlinScript ? 'implementation("$dvAndroidWebrtcLibrary")' : 'implementation "$dvAndroidWebrtcLibrary"';
  final String separator = stripped.endsWith('\n') ? '' : '\n';
  return '$stripped$separator'
      '\n$_gradleStart\n'
      '// WebRTC, for DV.Calls. Written by dartvel build from dartvel.calls in\n'
      '// pubspec.yaml; removed when that is.\n'
      'dependencies {\n'
      '    $dependency\n'
      '}\n'
      '$_gradleEnd\n';
}

/// [text] without the block from [start] to [end], and the blank line in
/// front of it.
String _strip(String text, String start, String end) {
  final int from = text.indexOf(start);
  if (from < 0) return text;
  final int to = text.indexOf(end, from);
  if (to < 0) return text;
  int cut = from;
  if (cut >= 2 && text.substring(cut - 2, cut) == '\n\n') cut -= 1;
  int after = to + end.length;
  if (after < text.length && text[after] == '\n') after += 1;
  return text.substring(0, cut) + text.substring(after);
}

const String _manifestStart = '    <!-- dartvel.calls: start -->\n';
const String _manifestEnd = '    <!-- dartvel.calls: end -->\n';

String _removeManifestBlock(String text) {
  final int from = text.indexOf(_manifestStart);
  if (from < 0) return text;
  final int to = text.indexOf(_manifestEnd, from);
  if (to < 0) return text;
  return text.substring(0, from) + text.substring(to + _manifestEnd.length);
}

/// [manifest] with what a call needs: the microphone, changing the audio
/// route to the speaker, and INTERNET (which Flutter's template declares
/// only for debug and profile). The microphone is declared optional, so the
/// store still offers the app to a device without one; such a device answers
/// `unavailable` with a reason instead. A permission another block already
/// declares is not declared again, because the manifest merger refuses two
/// lines for one name.
String dvAndroidCallsManifest(String manifest, {required bool include}) {
  final String out = _removeManifestBlock(manifest);
  if (!include) return out;
  final int application = out.indexOf('<application');
  if (application < 0) return out;
  final List<String> permissions = <String>[
    'android.permission.RECORD_AUDIO',
    'android.permission.MODIFY_AUDIO_SETTINGS',
    'android.permission.INTERNET',
  ].where((String name) => !out.contains('"$name"')).toList();
  final StringBuffer block = StringBuffer()
    ..write(_manifestStart)
    ..writeln('    <!-- DV.Calls, from dartvel.calls in pubspec.yaml. Written by dartvel')
    ..writeln('         build; removed when that is. -->');
  for (final String name in permissions) {
    block.writeln('    <uses-permission android:name="$name"/>');
  }
  if (!out.contains('"android.hardware.microphone"')) {
    block.writeln('    <uses-feature android:name="android.hardware.microphone" android:required="false"/>');
  }
  block.write(_manifestEnd);
  final int lineStart = out.lastIndexOf('\n', application) + 1;
  return out.substring(0, lineStart) + block.toString() + out.substring(lineStart);
}

/// The bridge, as Java.
String dvAndroidCallsBridgeSource() => r'''
// GENERATED by dartvel build from dartvel.calls. Do not edit: the next build
// writes it again.
//
// One-to-one audio calls for DV.Calls, reached from Dart over JNI. Dart
// starts an operation, polls for its answer, and drains the connection's
// changes. Every answer is a JSON object; a failure is {"error": "..."} and
// a device that cannot call is {"unavailable": "..."}, never an exception
// thrown across JNI. Nothing here calls into Dart.
package dev.dartvel.jni;

import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import org.webrtc.AudioSource;
import org.webrtc.AudioTrack;
import org.webrtc.CandidatePairChangeEvent;
import org.webrtc.DataChannel;
import org.webrtc.IceCandidate;
import org.webrtc.MediaConstraints;
import org.webrtc.MediaStream;
import org.webrtc.PeerConnection;
import org.webrtc.PeerConnectionFactory;
import org.webrtc.RtpReceiver;
import org.webrtc.SdpObserver;
import org.webrtc.SessionDescription;
import org.webrtc.audio.JavaAudioDeviceModule;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicLong;

public final class DartvelCalls {
  private DartvelCalls() {}

  /// How long a description waits for route gathering before it is handed
  /// over with the routes found so far.
  private static final long GATHER_LIMIT_MS = 3000;

  /// How long a person is given to answer the microphone dialog.
  private static final long PERMISSION_LIMIT_MS = 120000;

  private static final Map<String, String> answers = new ConcurrentHashMap<>();
  private static final ConcurrentLinkedQueue<String> states = new ConcurrentLinkedQueue<>();
  private static final AtomicLong nextId = new AtomicLong();

  /// Every operation runs here, one after another: each waits on WebRTC's
  /// own threads, and none may block the main thread or Flutter's.
  private static final ExecutorService worker = Executors.newSingleThreadExecutor();

  private static PeerConnectionFactory factory;
  private static boolean initialized;
  private static JavaAudioDeviceModule audioModule;
  private static PeerConnection connection;
  private static AudioSource source;
  private static AudioTrack track;
  private static DataChannel hangUps;
  private static volatile boolean channelOpened;
  private static volatile CountDownLatch gathered;

  private static boolean audioChanged;
  private static int savedMode;
  private static boolean savedSpeaker;

  /// Starts [request] (a JSON object with an "op") and answers its id.
  public static String start(String request) {
    final String id = Long.toString(nextId.incrementAndGet());
    worker.execute(() -> {
      try {
        answers.put(id, dispatch(new JSONObject(request)).toString());
      } catch (Throwable error) {
        answers.put(id, object("error", "the call could not be handled: " + error).toString());
      }
    });
    return id;
  }

  /// The answer to request [id], or null while it is still running.
  public static String poll(String id) {
    return answers.remove(id);
  }

  /// The connection's changes since the last drain, as a JSON array of
  /// "connecting", "connected", "disconnected", "failed" and "closed".
  public static String drainStates() {
    final JSONArray out = new JSONArray();
    String next;
    while ((next = states.poll()) != null) out.put(next);
    return out.toString();
  }

  private static JSONObject dispatch(JSONObject request) throws Exception {
    switch (request.getString("op")) {
      case "available":
        return available();
      case "open":
        return open(request.optJSONArray("iceServers"));
      case "offer":
        return describe(true, null);
      case "answer":
        return describe(false, request.getString("sdp"));
      case "accept":
        return accept(request.getString("sdp"));
      case "close":
        close();
        return new JSONObject();
      default:
        return object("error", "unknown operation " + request.getString("op"));
    }
  }

  // -- can this device call ---------------------------------------------------

  private static String noMicrophone(Context context) {
    if (!context.getPackageManager().hasSystemFeature(PackageManager.FEATURE_MICROPHONE)) {
      return "This device has no microphone.";
    }
    return null;
  }

  private static JSONObject available() throws JSONException {
    final Context context = DartvelContext.context();
    final JSONObject out = new JSONObject();
    if (context == null) {
      out.put("available", false);
      out.put("problem", "Android has not started the app's Context yet.");
      return out;
    }
    final String problem = noMicrophone(context);
    out.put("available", problem == null);
    if (problem != null) out.put("problem", problem);
    return out;
  }

  private static boolean microphoneGranted(Context context) {
    return Build.VERSION.SDK_INT < 23
        || context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
  }

  /// Asks for the microphone through the permission activity every Dartvel
  /// Android build has, and waits for the person's answer.
  private static boolean askForMicrophone(Context context) throws InterruptedException {
    if (microphoneGranted(context)) return true;
    final int ask = DartvelActivityBridge.begin("permissions", "{\"permission\":\"microphone\"}");
    if (ask < 0) return false;
    final long deadline = System.currentTimeMillis() + PERMISSION_LIMIT_MS;
    while (System.currentTimeMillis() < deadline) {
      if (DartvelActivityBridge.poll(ask) != null) break;
      Thread.sleep(200);
    }
    return microphoneGranted(context);
  }

  /// Whether the microphone really opens: a device can report the feature
  /// and still refuse to record (another app holding it, a broken driver).
  private static boolean microphoneOpens() {
    final int rate = 48000;
    final int size = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
    if (size <= 0) return false;
    AudioRecord probe = null;
    try {
      probe = new AudioRecord(MediaRecorder.AudioSource.VOICE_COMMUNICATION, rate,
          AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, size);
      return probe.getState() == AudioRecord.STATE_INITIALIZED;
    } catch (Throwable error) {
      return false;
    } finally {
      if (probe != null) probe.release();
    }
  }

  // -- opening ----------------------------------------------------------------

  private static JSONObject open(JSONArray servers) throws Exception {
    close();
    final Context context = DartvelContext.context();
    if (context == null) return object("unavailable", "Android has not started the app's Context yet.");
    final String missing = noMicrophone(context);
    if (missing != null) return object("unavailable", missing);
    if (!askForMicrophone(context)) return object("unavailable", "Microphone permission was refused.");
    if (!microphoneOpens()) {
      return object("unavailable", "The microphone could not be opened. Another app may be using it.");
    }

    if (!initialized) {
      initialized = true;
      PeerConnectionFactory.initialize(PeerConnectionFactory.InitializationOptions.builder(context.getApplicationContext())
          .createInitializationOptions());
    }
    audioModule = JavaAudioDeviceModule.builder(context.getApplicationContext())
        .setUseHardwareAcousticEchoCanceler(JavaAudioDeviceModule.isBuiltInAcousticEchoCancelerSupported())
        .setUseHardwareNoiseSuppressor(JavaAudioDeviceModule.isBuiltInNoiseSuppressorSupported())
        .setAudioRecordErrorCallback(new JavaAudioDeviceModule.AudioRecordErrorCallback() {
          @Override
          public void onWebRtcAudioRecordInitError(String message) {
            states.add("failed");
          }

          @Override
          public void onWebRtcAudioRecordStartError(
              JavaAudioDeviceModule.AudioRecordStartErrorCode code, String message) {
            states.add("failed");
          }

          @Override
          public void onWebRtcAudioRecordError(String message) {
            states.add("failed");
          }
        })
        .createAudioDeviceModule();
    factory = PeerConnectionFactory.builder().setAudioDeviceModule(audioModule).createPeerConnectionFactory();

    final List<PeerConnection.IceServer> ice = new ArrayList<>();
    if (servers != null) {
      for (int i = 0; i < servers.length(); i++) {
        final JSONObject server = servers.getJSONObject(i);
        final JSONArray urls = server.optJSONArray("urls");
        final List<String> list = new ArrayList<>();
        if (urls != null) {
          for (int u = 0; u < urls.length(); u++) list.add(urls.getString(u));
        } else if (server.has("urls")) {
          list.add(server.getString("urls"));
        }
        if (list.isEmpty()) continue;
        ice.add(PeerConnection.IceServer.builder(list)
            .setUsername(server.optString("username", ""))
            .setPassword(server.optString("credential", ""))
            .createIceServer());
      }
    }
    final PeerConnection.RTCConfiguration config = new PeerConnection.RTCConfiguration(ice);
    config.sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN;
    config.continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_ONCE;
    connection = factory.createPeerConnection(config, observer);
    if (connection == null) return object("error", "WebRTC could not create a peer connection.");

    source = factory.createAudioSource(new MediaConstraints());
    track = factory.createAudioTrack("dartvel-audio", source);
    track.setEnabled(true);
    connection.addTrack(track, Collections.singletonList("dartvel"));
    // A channel both sides open with the same id, so neither has to offer
    // it. WebRTC has no hang-up message; this channel closing is how one
    // side learns the other closed its connection, at once rather than
    // after the network times out. The web backend opens the same one.
    final DataChannel.Init init = new DataChannel.Init();
    init.negotiated = true;
    init.id = 0;
    channelOpened = false;
    hangUps = connection.createDataChannel("dartvel-call", init);
    if (hangUps != null) {
      final DataChannel watched = hangUps;
      watched.registerObserver(new DataChannel.Observer() {
        @Override
        public void onBufferedAmountChange(long amount) {}

        @Override
        public void onStateChange() {
          final DataChannel.State state = watched.state();
          if (state == DataChannel.State.OPEN) {
            channelOpened = true;
          } else if (state == DataChannel.State.CLOSED && channelOpened) {
            states.add("closed");
          }
        }

        @Override
        public void onMessage(DataChannel.Buffer buffer) {}
      });
    }
    routeToSpeaker(context);
    return new JSONObject();
  }

  /// Communication mode with the speaker on: a TV has no earpiece, and a
  /// phone held away from the face is a speakerphone. Restored by close().
  private static void routeToSpeaker(Context context) {
    final AudioManager audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
    if (audio == null) return;
    savedMode = audio.getMode();
    savedSpeaker = audio.isSpeakerphoneOn();
    audioChanged = true;
    audio.setMode(AudioManager.MODE_IN_COMMUNICATION);
    if (Build.VERSION.SDK_INT >= 31) {
      for (AudioDeviceInfo device : audio.getAvailableCommunicationDevices()) {
        if (device.getType() == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER) {
          audio.setCommunicationDevice(device);
          return;
        }
      }
      // No built-in speaker (a TV playing through HDMI): the system's own
      // choice of output is the right one.
      return;
    }
    audio.setSpeakerphoneOn(true);
  }

  private static void restoreAudio() {
    if (!audioChanged) return;
    audioChanged = false;
    final Context context = DartvelContext.context();
    if (context == null) return;
    final AudioManager audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
    if (audio == null) return;
    if (Build.VERSION.SDK_INT >= 31) {
      audio.clearCommunicationDevice();
    } else {
      audio.setSpeakerphoneOn(savedSpeaker);
    }
    audio.setMode(savedMode);
  }

  // -- descriptions -----------------------------------------------------------

  /// Makes the offer ([offer] true) or applies [remoteOffer] and makes the
  /// answer, then waits for gathering and answers the complete SDP.
  private static JSONObject describe(boolean offer, String remoteOffer) throws Exception {
    if (connection == null) return object("error", "open the call first");
    if (!offer) set(false, new SessionDescription(SessionDescription.Type.OFFER, remoteOffer));
    final SessionDescription made = create(offer);
    gathered = new CountDownLatch(1);
    set(true, made);
    if (connection.iceGatheringState() != PeerConnection.IceGatheringState.COMPLETE) {
      gathered.await(GATHER_LIMIT_MS, TimeUnit.MILLISECONDS);
    }
    final SessionDescription local = connection.getLocalDescription();
    return object("sdp", local != null ? local.description : made.description);
  }

  private static JSONObject accept(String answer) throws Exception {
    if (connection == null) return object("error", "open the call first");
    set(false, new SessionDescription(SessionDescription.Type.ANSWER, answer));
    return new JSONObject();
  }

  private static SessionDescription create(boolean offer) throws Exception {
    final SessionDescription[] made = new SessionDescription[1];
    final String[] failure = new String[1];
    final CountDownLatch done = new CountDownLatch(1);
    final SdpObserver answer = new SdpObserver() {
      @Override
      public void onCreateSuccess(SessionDescription description) {
        made[0] = description;
        done.countDown();
      }

      @Override
      public void onCreateFailure(String error) {
        failure[0] = error;
        done.countDown();
      }

      @Override
      public void onSetSuccess() {}

      @Override
      public void onSetFailure(String error) {}
    };
    final MediaConstraints constraints = new MediaConstraints();
    constraints.mandatory.add(new MediaConstraints.KeyValuePair("OfferToReceiveAudio", "true"));
    if (offer) {
      connection.createOffer(answer, constraints);
    } else {
      connection.createAnswer(answer, constraints);
    }
    if (!done.await(10, TimeUnit.SECONDS)) throw new Exception("WebRTC did not make a description in time");
    if (failure[0] != null) throw new Exception(failure[0]);
    return made[0];
  }

  private static void set(boolean local, SessionDescription description) throws Exception {
    final String[] failure = new String[1];
    final CountDownLatch done = new CountDownLatch(1);
    final SdpObserver answer = new SdpObserver() {
      @Override
      public void onCreateSuccess(SessionDescription made) {}

      @Override
      public void onCreateFailure(String error) {}

      @Override
      public void onSetSuccess() {
        done.countDown();
      }

      @Override
      public void onSetFailure(String error) {
        failure[0] = error;
        done.countDown();
      }
    };
    if (local) {
      connection.setLocalDescription(answer, description);
    } else {
      connection.setRemoteDescription(answer, description);
    }
    if (!done.await(10, TimeUnit.SECONDS)) throw new Exception("WebRTC did not apply the description in time");
    if (failure[0] != null) throw new Exception("The other side's description was refused: " + failure[0]);
  }

  // -- the connection's changes -----------------------------------------------

  private static final PeerConnection.Observer observer = new PeerConnection.Observer() {
    public void onConnectionChange(PeerConnection.PeerConnectionState state) {
      switch (state) {
        case CONNECTING:
          states.add("connecting");
          break;
        case CONNECTED:
          states.add("connected");
          break;
        case DISCONNECTED:
          states.add("disconnected");
          break;
        case FAILED:
          states.add("failed");
          break;
        case CLOSED:
          states.add("closed");
          break;
        default:
          break;
      }
    }

    public void onIceGatheringChange(PeerConnection.IceGatheringState state) {
      final CountDownLatch waiting = gathered;
      if (state == PeerConnection.IceGatheringState.COMPLETE && waiting != null) waiting.countDown();
    }

    public void onSignalingChange(PeerConnection.SignalingState state) {}

    public void onIceConnectionChange(PeerConnection.IceConnectionState state) {}

    public void onIceConnectionReceivingChange(boolean receiving) {}

    public void onIceCandidate(IceCandidate candidate) {}

    public void onIceCandidatesRemoved(IceCandidate[] candidates) {}

    public void onSelectedCandidatePairChanged(CandidatePairChangeEvent event) {}

    public void onAddStream(MediaStream stream) {}

    public void onRemoveStream(MediaStream stream) {}

    public void onDataChannel(DataChannel channel) {}

    public void onRenegotiationNeeded() {}

    public void onAddTrack(RtpReceiver receiver, MediaStream[] streams) {}
  };

  // -- closing ----------------------------------------------------------------

  /// Each step on its own: disposing the connection can already have
  /// disposed what it owned, and WebRTC says so by throwing. A half-closed
  /// call must still give the microphone and the audio route back.
  private static void close() {
    final DataChannel channel = hangUps;
    hangUps = null;
    quietly(() -> {
      if (channel != null) {
        channel.unregisterObserver();
        channel.close();
        channel.dispose();
      }
    });
    final PeerConnection closing = connection;
    connection = null;
    quietly(() -> {
      if (closing != null) closing.dispose();
    });
    final AudioTrack oldTrack = track;
    track = null;
    quietly(() -> {
      if (oldTrack != null) oldTrack.dispose();
    });
    final AudioSource oldSource = source;
    source = null;
    quietly(() -> {
      if (oldSource != null) oldSource.dispose();
    });
    final PeerConnectionFactory oldFactory = factory;
    factory = null;
    quietly(() -> {
      if (oldFactory != null) oldFactory.dispose();
    });
    final JavaAudioDeviceModule oldModule = audioModule;
    audioModule = null;
    quietly(() -> {
      if (oldModule != null) oldModule.release();
    });
    quietly(DartvelCalls::restoreAudio);
    states.clear();
  }

  private static void quietly(Runnable step) {
    try {
      step.run();
    } catch (Throwable ignored) {
      // Already released; nothing left to give back.
    }
  }

  private static JSONObject object(String key, Object value) {
    final JSONObject out = new JSONObject();
    try {
      out.put(key, value);
    } catch (JSONException ignored) {
      // Not thrown for a String key and a non-null value.
    }
    return out;
  }
}
''';
