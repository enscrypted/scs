using System;
using System.Collections.Generic;
using System.Text;
using Unity.XR.CoreUtils;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEngine.SpatialTracking;

namespace SCS.Editor.Build
{
    /// <summary>
    /// Generates the Bootstrap scene: a minimal XR rig, a world-locked reference cube and an empty
    /// <c>SCS</c> root, then every <see cref="IBootstrapSceneContributor"/> in order. The scene is a
    /// gitignored build artifact (ROADMAP section 3, convention 7): never edit, commit or merge it;
    /// regenerate it. <see cref="ScsBuild"/> regenerates it before every build.
    /// Batchmode (Editor closed):
    ///   Unity -batchmode -quit -projectPath SCS-Unity-Project -buildTarget Android
    ///         -executeMethod SCS.Editor.Build.BootstrapSceneBuilder.Rebuild -logFile -
    /// </summary>
    public static class BootstrapSceneBuilder
    {
        public const string ScenePath = SceneFolder + "/Bootstrap.unity";
        const string ScenesFolder = "Assets/Scenes";
        const string SceneFolder = ScenesFolder + "/Generated";

        // Rig values follow the XREAL SDK's own rig (its "XR Interaction Setup" prefab nests the XR
        // Interaction Toolkit 3.7 starter rig and sets a solid black background); read, not copied.
        // The SDK requests no tracking origin mode, so neither do we (verified on device in task-03).
        const XROrigin.TrackingOriginMode OriginMode = XROrigin.TrackingOriginMode.NotSpecified;
        const float CameraYOffsetMetres = 1.36144f;
        const float NearClipMetres = 0.01f;   // close enough for text near the face
        const float FarClipMetres = 1000f;

        // A small cube 1 m ahead of the starting head position, for the task-03 6DoF check: it must
        // stay put in the room while the wearer walks around it.
        const string ReferenceCubeName = "Reference Cube";
        const float ReferenceCubeDistanceMetres = 1f;
        const float ReferenceCubeSizeMetres = 0.1f;

        [MenuItem("SCS/Rebuild Bootstrap Scene")]
        static void RebuildFromMenu()
        {
            // The new scene replaces the open ones; let the user save their work first.
            if (EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo())
                Rebuild();
        }

        /// <summary>Generates and saves the scene at <see cref="ScenePath"/>; throws on failure.</summary>
        public static void Rebuild()
        {
            EnsureFolder("Assets", "Scenes");
            EnsureFolder(ScenesFolder, "Generated");

            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            var context = CreateRig(scene);
            CreateReferenceCube();

            foreach (var contributor in FindContributors())
            {
                Debug.Log($"[SCS] Bootstrap contributor {contributor.GetType().FullName} (Order {contributor.Order})");
                contributor.Contribute(context);
            }

            if (!EditorSceneManager.SaveScene(scene, ScenePath))
                throw new InvalidOperationException($"[SCS] Could not save the Bootstrap scene to {ScenePath}.");
            Debug.Log($"[SCS] Bootstrap scene written to {ScenePath}:\n{DescribeScene(scene)}");
        }

        static BootstrapSceneContext CreateRig(Scene scene)
        {
            var originObject = new GameObject("XR Origin");
            var offsetObject = new GameObject("Camera Offset");
            offsetObject.transform.SetParent(originObject.transform, false);

            var cameraObject = new GameObject("Main Camera");
            cameraObject.tag = "MainCamera";
            cameraObject.transform.SetParent(offsetObject.transform, false);
            var camera = cameraObject.AddComponent<Camera>();
            // Black renders as transparent on the glasses' see-through optics.
            camera.clearFlags = CameraClearFlags.SolidColor;
            camera.backgroundColor = Color.black;
            camera.nearClipPlane = NearClipMetres;
            camera.farClipPlane = FarClipMetres;
            cameraObject.AddComponent<AudioListener>();

            var poseDriver = cameraObject.AddComponent<TrackedPoseDriver>();
            poseDriver.SetPoseSource(TrackedPoseDriver.DeviceType.GenericXRDevice, TrackedPoseDriver.TrackedPose.Center);
            poseDriver.trackingType = TrackedPoseDriver.TrackingType.RotationAndPosition;
            poseDriver.updateType = TrackedPoseDriver.UpdateType.UpdateAndBeforeRender;

            var origin = originObject.AddComponent<XROrigin>();
            origin.Origin = originObject;
            origin.CameraFloorOffsetObject = offsetObject;
            origin.Camera = camera;
            origin.RequestedTrackingOriginMode = OriginMode;
            origin.CameraYOffset = CameraYOffsetMetres;

            var scsRoot = new GameObject("SCS");
            return new BootstrapSceneContext(scene, origin, camera, scsRoot);
        }

        static void CreateReferenceCube()
        {
            // Mesh and renderer only: a primitive would also add a BoxCollider, which needs the
            // physics module, and nothing here needs collisions.
            var cube = new GameObject(ReferenceCubeName);
            cube.transform.position = new Vector3(0f, CameraYOffsetMetres, ReferenceCubeDistanceMetres);
            cube.transform.localScale = Vector3.one * ReferenceCubeSizeMetres;
            cube.AddComponent<MeshFilter>().sharedMesh = Resources.GetBuiltinResource<Mesh>("Cube.fbx");
            cube.AddComponent<MeshRenderer>().sharedMaterial = AssetDatabase.GetBuiltinExtraResource<Material>("Default-Material.mat");
        }

        static List<IBootstrapSceneContributor> FindContributors()
        {
            var types = new List<Type>();
            foreach (var type in TypeCache.GetTypesDerivedFrom<IBootstrapSceneContributor>())
            {
                if (!type.IsAbstract && !type.IsInterface && !type.ContainsGenericParameters)
                    types.Add(type);
            }

            var contributors = new List<IBootstrapSceneContributor>(types.Count);
            foreach (var type in types)
            {
                if (type.GetConstructor(Type.EmptyTypes) == null)
                    throw new InvalidOperationException($"[SCS] Bootstrap contributor {type.FullName} needs a public parameterless constructor.");
                contributors.Add((IBootstrapSceneContributor)Activator.CreateInstance(type));
            }

            // TypeCache order is not guaranteed; the type and assembly names break ties so every build matches.
            contributors.Sort((a, b) =>
            {
                var byOrder = a.Order.CompareTo(b.Order);
                if (byOrder != 0)
                    return byOrder;
                var byName = string.CompareOrdinal(a.GetType().FullName, b.GetType().FullName);
                return byName != 0 ? byName : string.CompareOrdinal(a.GetType().Assembly.FullName, b.GetType().Assembly.FullName);
            });
            return contributors;
        }

        /// <summary>One line per object: hierarchy path and component types, in hierarchy order.</summary>
        public static string DescribeScene(Scene scene)
        {
            var text = new StringBuilder();
            foreach (var root in scene.GetRootGameObjects())
                Describe(root.transform, root.name, text);
            return text.ToString();
        }

        static void Describe(Transform transform, string path, StringBuilder text)
        {
            text.Append("  ").Append(path).Append(" [");
            var components = transform.GetComponents<Component>();
            for (var i = 0; i < components.Length; i++)
            {
                if (i > 0)
                    text.Append(", ");
                text.Append(components[i] == null ? "<missing script>" : components[i].GetType().Name);
            }
            text.Append("]\n");
            foreach (Transform child in transform)
                Describe(child, path + "/" + child.name, text);
        }

        static void EnsureFolder(string parent, string name)
        {
            if (!AssetDatabase.IsValidFolder(parent + "/" + name))
                AssetDatabase.CreateFolder(parent, name);
        }
    }
}
