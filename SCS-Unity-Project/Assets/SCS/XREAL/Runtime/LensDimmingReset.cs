using System.Collections;
using Unity.XR.XREAL;
using UnityEngine;
using UnityEngine.XR.Management;

namespace SCS.XREAL
{
    /// <summary>
    /// Sets the glasses' electrochromic lens dimming to Clear once at startup. The One Pro keeps its
    /// last dimming level (Clear, Shade or Theatre) across sessions, and captions need a clear view
    /// of the room and the speakers. Runs without any scene object; logs with the [SCS.XREAL] prefix.
    /// </summary>
    static class LensDimmingReset
    {
        internal const string LogPrefix = "[SCS.XREAL]";

        // Level 0 is Clear: in the SDK's own dimming control (Interaction Basics sample, 3.1.9 Preview)
        // level 0 uses the clear-lens icon and the highest level the darkest one. Confirm on device.
        internal const int ClearLevel = 0;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void OnLoad()
        {
#if UNITY_ANDROID && !UNITY_EDITOR
            var host = new GameObject("SCS.LensDimmingReset");
            host.hideFlags = HideFlags.HideInHierarchy;
            Object.DontDestroyOnLoad(host);
            host.AddComponent<Runner>();
#else
            Debug.Log($"{LogPrefix} Lens dimming reset skipped: it runs only on an Android device.");
#endif
        }

        /// <summary>Waits for the XREAL session, sets Clear once, then destroys itself.</summary>
        sealed class Runner : MonoBehaviour
        {
            const int MaxAttempts = 20;
            const float RetryIntervalSeconds = 0.5f;

            IEnumerator Start()
            {
                var wait = new WaitForSecondsRealtime(RetryIntervalSeconds);
                for (var attempt = 1; attempt <= MaxAttempts; attempt++)
                {
                    if (IsXrealSessionRunning() && TrySetClear(attempt))
                    {
                        Destroy(gameObject);
                        yield break;
                    }
                    yield return wait;
                }

                Debug.LogWarning($"{LogPrefix} Lens dimming not set to Clear after {MaxAttempts} attempts " +
                                 $"({MaxAttempts * RetryIntervalSeconds} s): XREAL session not running or EC control unavailable.");
                Destroy(gameObject);
            }

            static bool IsXrealSessionRunning()
            {
                var settings = XRGeneralSettings.Instance;
                if (settings == null || settings.Manager == null)
                    return false;
                return settings.Manager.isInitializationComplete && settings.Manager.activeLoader is XREALXRLoader;
            }

            static bool TrySetClear(int attempt)
            {
                var levelCount = 0;
                if (!XREALPlugin.GetEcLevelCount(ref levelCount) || levelCount <= 0)
                {
                    Debug.Log($"{LogPrefix} Lens dimming: level count not available yet (attempt {attempt}).");
                    return false;
                }

                var before = -1;
                XREALPlugin.GetEcLevel(ref before);
                if (before == ClearLevel)
                {
                    Debug.Log($"{LogPrefix} Lens dimming already Clear (level {ClearLevel} of {levelCount}).");
                    return true;
                }

                var ok = XREALPlugin.SetEcLevel(ClearLevel);
                var after = -1;
                XREALPlugin.GetEcLevel(ref after);
                Debug.Log($"{LogPrefix} Lens dimming set to Clear: levels={levelCount} before={before} " +
                          $"after={after} ok={ok} (attempt {attempt}).");
                return ok;
            }
        }
    }
}
