using UnityEditor;
using UnityEditor.Build;
using UnityEngine;
using UnityEngine.Rendering;
#if SCS_XREAL
using Unity.XR.XREAL;
using UnityEditor.XR.Management;
using UnityEditor.XR.Management.Metadata;
using UnityEngine.XR.Management;
#endif

namespace SCS.Editor
{
    /// <summary>
    /// Applies the reviewed first-open project settings listed in SCS-Unity-Project/AGENTS.md,
    /// plus the requirements of XREAL's own project validator.
    /// Batchmode (Editor closed):
    ///   Unity -batchmode -quit -projectPath SCS-Unity-Project -buildTarget Android
    ///         -executeMethod SCS.Editor.ProjectSettingsSetup.Apply -logFile -
    /// </summary>
    public static class ProjectSettingsSetup
    {
        const string ApplicationId = "io.github.enscrypted.scs";
        const string XrealLoaderType = "Unity.XR.XREAL.XREALXRLoader";
        const string XrSettingsPath = "Assets/XR/XRGeneralSettingsPerBuildTarget.asset";

        [MenuItem("SCS/Apply Project Settings")]
        public static void Apply()
        {
            EditorSettings.serializationMode = SerializationMode.ForceText;
            VersionControlSettings.mode = "Visible Meta Files";

            var android = NamedBuildTarget.Android;
            PlayerSettings.companyName = "enscrypted";
            PlayerSettings.productName = "SCS";
            PlayerSettings.SetApplicationIdentifier(android, ApplicationId);
            PlayerSettings.SetScriptingBackend(android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.OpenGLES3 });
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel29;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            PlayerSettings.Android.forceInternetPermission = false;

#if SCS_XREAL
            ConfigureXreal();
#else
            Debug.LogWarning("[SCS] XREAL SDK not present; XR settings were not changed.");
#endif
            AssetDatabase.SaveAssets();
            Debug.Log("[SCS] Project settings applied.");
        }

#if SCS_XREAL
        static void ConfigureXreal()
        {
            if (!EditorBuildSettings.TryGetConfigObject(XRGeneralSettings.k_SettingsKey, out XRGeneralSettingsPerBuildTarget perTarget))
            {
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
                // The asset exists after the loader is added but is only registered as a config
                // object once the XR settings UI has been opened; register it here instead.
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
            // Samsung Android 16+ requirement (XREAL SDK 3.1.9 Preview release notes).
            xreal.SupportMultiResume = false;
            EditorUtility.SetDirty(xreal);
#else
            Debug.LogWarning("[SCS] Active build target is not Android; re-run with -buildTarget Android to disable Support Multi Resume.");
#endif
        }
#endif
    }
}
