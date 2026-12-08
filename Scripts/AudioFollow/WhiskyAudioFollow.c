/*
 * WhiskyAudioFollow.c
 *
 * Experimental, opt-in helper injected into the Wine process.
 *
 * Wine's CoreAudio driver binds each shared-mode render stream to the physical
 * output device that happened to be the macOS default when the stream was
 * created. If the user switches the system output while a game is running
 * (headphones plugged in, AirPods connect, monitor switched, ...), every other
 * app follows the new default but the game keeps playing to the old device
 * until it is restarted.
 *
 * This shim interposes the AudioToolbox output-unit calls, remembers which
 * units Wine created and which of them are playing, and listens for changes to
 * `kAudioHardwarePropertyDefaultOutputDevice`. On a change it retargets every
 * playing unit to the new default device (stop -> set CurrentDevice -> start).
 *
 * It never changes game behaviour unless the launcher explicitly injects it
 * (Whisky only adds it to DYLD_INSERT_LIBRARIES when the opt-in flag is on).
 * All failures are silent: if anything goes wrong the process behaves as if
 * the shim were not present.
 *
 * Set WHISKY_AUDIO_FOLLOW_DEBUG=1 to emit diagnostics on stderr (they end up
 * in the Whisky/Wine log).
 */

#include <AudioToolbox/AudioToolbox.h>
#include <CoreAudio/CoreAudio.h>

#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_TRACKED_UNITS 64

static pthread_mutex_t g_lock;
static int g_lockReady = 0;

static AudioUnit g_units[MAX_TRACKED_UNITS];
static unsigned char g_playing[MAX_TRACKED_UNITS];
static int g_unitCount = 0;

static int g_debug = 0;

static void debugLog(const char *format, ...) __attribute__((format(printf, 1, 2)));
static void debugLog(const char *format, ...)
{
    if (!g_debug) {
        return;
    }
    va_list args;
    va_start(args, format);
    fputs("[audio-follow] ", stderr);
    vfprintf(stderr, format, args);
    fputc('\n', stderr);
    va_end(args);
}

static void trackUnit(AudioUnit unit)
{
    if (!g_lockReady || unit == NULL) {
        return;
    }
    pthread_mutex_lock(&g_lock);
    for (int i = 0; i < g_unitCount; i++) {
        if (g_units[i] == unit) {
            pthread_mutex_unlock(&g_lock);
            return;
        }
    }
    if (g_unitCount < MAX_TRACKED_UNITS) {
        g_units[g_unitCount] = unit;
        g_playing[g_unitCount] = 0;
        g_unitCount++;
        debugLog("tracking output unit %p (total %d)", (void *)unit, g_unitCount);
    } else {
        debugLog("unit table full, not tracking %p", (void *)unit);
    }
    pthread_mutex_unlock(&g_lock);
}

static void setPlaying(AudioUnit unit, int playing)
{
    if (!g_lockReady || unit == NULL) {
        return;
    }
    pthread_mutex_lock(&g_lock);
    for (int i = 0; i < g_unitCount; i++) {
        if (g_units[i] == unit) {
            g_playing[i] = playing ? 1 : 0;
            break;
        }
    }
    pthread_mutex_unlock(&g_lock);
}

static OSStatus retargetUnitToDevice(AudioUnit unit, AudioDeviceID device)
{
    OSStatus stopStatus = AudioOutputUnitStop(unit);
    if (stopStatus != noErr) {
        debugLog("stop unit %p failed: %d", (void *)unit, (int)stopStatus);
        return stopStatus;
    }

    OSStatus setStatus = AudioUnitSetProperty(
        unit,
        kAudioOutputUnitProperty_CurrentDevice,
        kAudioUnitScope_Global,
        0,
        &device,
        sizeof(device)
    );
    if (setStatus != noErr) {
        debugLog("set device %u on unit %p failed: %d", (unsigned)device, (void *)unit, (int)setStatus);
    }

    OSStatus startStatus = AudioOutputUnitStart(unit);
    if (startStatus != noErr) {
        debugLog("restart unit %p failed: %d", (void *)unit, (int)startStatus);
    }
    return setStatus;
}

static void followDefaultOutputDevice(void)
{
    if (!g_lockReady) {
        return;
    }

    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 size = sizeof(device);
    OSStatus status = AudioObjectGetPropertyData(
        kAudioObjectSystemObject, &address, 0, NULL, &size, &device
    );
    if (status != noErr || device == kAudioObjectUnknown) {
        debugLog("could not resolve system default output device");
        return;
    }

    // Snapshot the playing units under the lock, then retarget outside it so
    // the interposed start/stop wrappers can take the lock without recursion.
    AudioUnit snapshot[MAX_TRACKED_UNITS];
    int snapshotCount = 0;
    pthread_mutex_lock(&g_lock);
    for (int i = 0; i < g_unitCount; i++) {
        if (g_playing[i]) {
            snapshot[snapshotCount++] = g_units[i];
        }
    }
    pthread_mutex_unlock(&g_lock);

    if (snapshotCount == 0) {
        debugLog("default output changed to %u, nothing playing", (unsigned)device);
        return;
    }

    debugLog("default output changed to %u, moving %d unit(s)", (unsigned)device, snapshotCount);
    for (int i = 0; i < snapshotCount; i++) {
        retargetUnitToDevice(snapshot[i], device);
    }
}

static OSStatus defaultDeviceListener(
    AudioObjectID objectID,
    UInt32 numberAddresses,
    const AudioObjectPropertyAddress addresses[],
    void *clientData
)
{
    (void)objectID;
    (void)numberAddresses;
    (void)addresses;
    (void)clientData;
    followDefaultOutputDevice();
    return noErr;
}

__attribute__((constructor))
static void whiskyAudioFollowInit(void)
{
    pthread_mutexattr_t attributes;
    if (pthread_mutexattr_init(&attributes) != 0) {
        return;
    }
    pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE);
    if (pthread_mutex_init(&g_lock, &attributes) != 0) {
        pthread_mutexattr_destroy(&attributes);
        return;
    }
    pthread_mutexattr_destroy(&attributes);
    g_lockReady = 1;

    const char *debug = getenv("WHISKY_AUDIO_FOLLOW_DEBUG");
    g_debug = debug != NULL && strcmp(debug, "0") != 0;

    AudioObjectPropertyAddress address = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    OSStatus status = AudioObjectAddPropertyListener(
        kAudioObjectSystemObject, &address, defaultDeviceListener, NULL
    );
    if (status != noErr) {
        debugLog("failed to register default-output listener: %d", (int)status);
    } else {
        debugLog("loaded and watching the system default output device");
    }
}

/*
 * dyld interposition. Each replacement calls the original symbol by name; dyld
 * rebinds that call to the original implementation so there is no recursion.
 */

static OSStatus replaceAudioComponentInstanceNew(AudioComponent component, AudioComponentInstance *instance);
static OSStatus replaceAudioOutputUnitStart(AudioUnit unit);
static OSStatus replaceAudioOutputUnitStop(AudioUnit unit);
static void followDefaultOutputDevice(void);

static OSStatus replaceAudioComponentInstanceNew(AudioComponent component, AudioComponentInstance *instance)
{
    OSStatus status = AudioComponentInstanceNew(component, instance);
    if (status == noErr && instance != NULL && *instance != NULL) {
        AudioComponentDescription description;
        memset(&description, 0, sizeof(description));
        if (AudioComponentGetDescription(component, &description) == noErr &&
            description.componentType == kAudioUnitType_Output) {
            trackUnit(*instance);
        }
    }
    return status;
}

static OSStatus replaceAudioOutputUnitStart(AudioUnit unit)
{
    OSStatus status = AudioOutputUnitStart(unit);
    if (status == noErr) {
        setPlaying(unit, 1);
    }
    return status;
}

static OSStatus replaceAudioOutputUnitStop(AudioUnit unit)
{
    OSStatus status = AudioOutputUnitStop(unit);
    setPlaying(unit, 0);
    return status;
}

#define WHISKY_INTERPOSE(replacement, replacee) \
    __attribute__((used)) static struct { \
        const void *replacement; \
        const void *replacee; \
    } _whisky_interpose_##replacee \
        __attribute__((section("__DATA,__interpose"))) = { \
            (const void *)(unsigned long)&replacement, \
            (const void *)(unsigned long)&replacee \
        };

WHISKY_INTERPOSE(replaceAudioComponentInstanceNew, AudioComponentInstanceNew)
WHISKY_INTERPOSE(replaceAudioOutputUnitStart, AudioOutputUnitStart)
WHISKY_INTERPOSE(replaceAudioOutputUnitStop, AudioOutputUnitStop)
