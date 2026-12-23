using System.IO;
using SCS.Editor;
using Unity.XR.XREAL;
using UnityEditor;
using UnityEditor.XR.Management;
using UnityEditor.XR.Management.Metadata;
using UnityEngine;
using UnityEngine.XR.Management;

namespace SCS.XREAL.Editor
{
    /// <summary>
    /// XREAL part of SCS > Apply Project Settings: XREAL loader on Android and Support Multi Resume off.
    /// This assembly compiles only when the XREAL SDK package is embedded (SCS_XREAL).
    /// </summary>
    [InitializeOnLoad]
    static class XrealSettingsSetup
    {
        const string XrealLoaderType = "Unity.XR.XREAL.XREALXRLoader";
        const string XrSettingsFolder = "Assets/XR";
        const string XrSettingsPath = XrSettingsFolder + "/XRGeneralSettingsPerBuildTarget.asset";

        static XrealSettingsSetup()
        {
            ProjectSettingsSetup.RegisterStep(Apply);
        }

        static void Apply()
        {
            if (!EditorBuildSettings.TryGetConfigObject(XRGeneralSettings.k_SettingsKey, out XRGeneralSettingsPerBuildTarget perTarget))
            {
                Directory.CreateDirectory(XrSettingsFolder);
                perTarget = ScriptableObject.CreateInstance<XRGeneralSettingsPerBuildTarget>();
                AssetDatabase.CreateAsset(perTarget, XrSettingsPath);
                EditorBuildSettings.AddConfigObject(XRGeneralSettings.k_SettingsKey, perTarget, true);
            }

            if (!perTarget.HasManagerSettingsForBuildTarget(BuildTargetGroup.Android))
                perTarget.CreateDefaultManagerSettingsForBuildTarget(BuildTargetGroup.Android);

            var manager = perTarget.ManagerSettingsForBuildTarget(BuildTargetGroup.Android);
            if (!XRPackageMetadataStore.AssignLoader(manager, XrealLoaderType, BuildTargetGroup.Android))
                Debug.LogError("[SCS] Could not assign the XREAL loader for Android.");
            EditorUtility.SetDirty(perTarget);

            var xreal = XREALSettings.GetSettings();
            if (xreal == null)
            {
                // The asset exists once the loader is added, but it is registered as a config object
                // only after the XR settings UI has been opened; register it here instead.
                var guids = AssetDatabase.FindAssets($"t:{nameof(XREALSettings)}");
                if (guids.Length == 0)
                {
                    Debug.LogError("[SCS] XREALSettings asset not found.");
                    return;
                }
                xreal = AssetDatabase.LoadAssetAtPath<XREALSettings>(AssetDatabase.GUIDToAssetPath(guids[0]));
                EditorBuildSettings.AddConfigObject(XREALSettings.k_SettingsKey, xreal, true);
            }
#if UNITY_ANDROID
            // XREALSettings declares SupportMultiResume only when the active target is Android.
            // Samsung Android 16+ requirement (XREAL SDK 3.1.9 Preview release notes).
            xreal.SupportMultiResume = false;
            EditorUtility.SetDirty(xreal);
#else
            Debug.LogWarning("[SCS] Active build target is not Android; re-run with -buildTarget Android to disable Support Multi Resume.");
#endif
        }
    }
}
