using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace SCS.Editor.Build
{
    /// <summary>
    /// Android build entry points. Each build applies the reviewed project settings, regenerates the
    /// Bootstrap scene and passes it to the build explicitly (EditorBuildSettings is never read).
    /// Use tools/unity/build.sh dev|release, which runs (Editor closed):
    ///   Unity -batchmode -quit -projectPath SCS-Unity-Project -buildTarget Android
    ///         -executeMethod SCS.Editor.Build.ScsBuild.BuildDevelopment -scsBuildOutput /abs/path/scs.apk
    /// Without -scsBuildOutput the APK goes to artifacts/builds/scs-{profile}-{UTC timestamp}.apk.
    /// The summary line starts with <see cref="SummaryPrefix"/>; build.sh parses it.
    /// </summary>
    public static class ScsBuild
    {
        public const string OutputArgument = "-scsBuildOutput";
        public const string SummaryPrefix = "[SCS.Build]";

        enum Profile
        {
            Development,
            Release
        }

        /// <summary>Development Build with script debugging (debuggable APK, profiler and debugger can attach).</summary>
        public static void BuildDevelopment()
        {
            Build(Profile.Development);
        }

        /// <summary>Release profile: no Development Build, no debugging. Debug-signed until release-licensing adds signing.</summary>
        public static void BuildRelease()
        {
            Build(Profile.Release);
        }

        static void Build(Profile profile)
        {
            var name = profile == Profile.Development ? "dev" : "release";
            BuildReport report = null;
            try
            {
                if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
                    throw new InvalidOperationException("The active build target is not Android; pass -buildTarget Android.");

                ProjectSettingsSetup.Apply();
                BootstrapSceneBuilder.Rebuild();

                // An APK, not an App Bundle or an exported Gradle project (per-user editor settings).
                EditorUserBuildSettings.buildAppBundle = false;
                EditorUserBuildSettings.exportAsGoogleAndroidProject = false;

                var output = OutputPath(name);
                Directory.CreateDirectory(Path.GetDirectoryName(output));
                var options = new BuildPlayerOptions
                {
                    scenes = new[] { BootstrapSceneBuilder.ScenePath },
                    target = BuildTarget.Android,
                    targetGroup = BuildTargetGroup.Android,
                    locationPathName = output,
                    // The only option that differs between the profiles; Unity also marks Development
                    // Builds debuggable. INTERNET is required for both (ProjectSettingsSetup).
                    options = profile == Profile.Development
                        ? BuildOptions.Development | BuildOptions.AllowDebugging
                        : BuildOptions.None
                };

                Debug.Log($"{SummaryPrefix} start profile={name} output={output}");
                report = BuildPipeline.BuildPlayer(options);
            }
            catch (Exception e)
            {
                Debug.LogException(e);
            }

            var succeeded = report != null && report.summary.result == BuildResult.Succeeded;
            if (report == null)
            {
                Debug.LogError($"{SummaryPrefix} profile={name} result=Exception (see the exception above)");
            }
            else
            {
                var summary = report.summary;
                var line = $"{SummaryPrefix} profile={name} result={summary.result} errors={summary.totalErrors} " +
                    $"warnings={summary.totalWarnings} reportedSize={summary.totalSize} " +
                    $"duration={summary.totalTime.TotalSeconds:F0}s output={summary.outputPath}";
                if (succeeded)
                    Debug.Log(line);
                else
                    Debug.LogError(line);
            }

            // With -quit Unity exits 0 after this method returns; a failed build must exit non-zero.
            if (!succeeded && Application.isBatchMode)
                EditorApplication.Exit(1);
        }

        static string OutputPath(string profileName)
        {
            var args = Environment.GetCommandLineArgs();
            for (var i = 0; i < args.Length - 1; i++)
            {
                if (args[i] == OutputArgument)
                    return Path.GetFullPath(args[i + 1]);
            }

            // Application.dataPath is SCS-Unity-Project/Assets; artifacts/ is at the repo root (gitignored).
            var repoRoot = Path.GetFullPath(Path.Combine(Application.dataPath, "..", ".."));
            var stamp = DateTime.UtcNow.ToString("yyyyMMdd'T'HHmmss'Z'");
            return Path.Combine(repoRoot, "artifacts", "builds", $"scs-{profileName}-{stamp}.apk");
        }
    }
}
