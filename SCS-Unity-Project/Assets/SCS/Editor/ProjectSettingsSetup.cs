using System;
using System.Collections.Generic;
using UnityEditor;
using UnityEditor.Build;
using UnityEngine;
using UnityEngine.Rendering;

namespace SCS.Editor
{
    /// <summary>
    /// Applies the reviewed first-open project settings listed in SCS-Unity-Project/AGENTS.md.
    /// Vendor-specific steps (for example XREAL) live in their own editor assemblies, compile only
    /// when the vendor SDK is present, and register themselves through <see cref="RegisterStep"/>.
    /// Batchmode (Editor closed):
    ///   Unity -batchmode -quit -projectPath SCS-Unity-Project -buildTarget Android
    ///         -executeMethod SCS.Editor.ProjectSettingsSetup.Apply -logFile -
    /// </summary>
    public static class ProjectSettingsSetup
    {
        const string ApplicationId = "io.github.enscrypted.scs";

        static readonly List<Action> s_ExtraSteps = new List<Action>();

        /// <summary>Registers an additional settings step (called from [InitializeOnLoad] code).</summary>
        public static void RegisterStep(Action step)
        {
            if (step != null && !s_ExtraSteps.Contains(step))
                s_ExtraSteps.Add(step);
        }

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

            if (s_ExtraSteps.Count == 0)
                Debug.LogWarning("[SCS] No vendor settings steps registered (is the XREAL SDK embedded?).");
            foreach (var step in s_ExtraSteps)
                step();

            AssetDatabase.SaveAssets();
            Debug.Log("[SCS] Project settings applied.");
        }
    }
}
