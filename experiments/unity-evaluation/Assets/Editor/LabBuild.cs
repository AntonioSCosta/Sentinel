using System;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Animations.Rigging;
using UnityEngine.Rendering;
using UnityEngine.Animations;
using UnityEngine.Playables;
using UnityEngine.Rendering.Universal;
using UnityEngine.SceneManagement;
using Object = UnityEngine.Object;

namespace Sentinel.UnityEvaluation
{
    internal static class LabBuild
    {
        internal const string Local = "Assets/Local";
        internal const string Generated = "Assets/Generated";
        internal const string Product = "SENTINEL-Unity-Evaluation-Lab-V1";

        [MenuItem("Sentinel/Generate Evaluation Lab")]
        public static void Generate()
        {
            ValidateInputs();
            EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            if (AssetDatabase.IsValidFolder(Generated))
                AssetDatabase.DeleteAsset(Generated);
            AssetDatabase.CreateFolder("Assets", "Generated");
            ConfigureSettings();
            ConfigureUrp();
            foreach (string model in Directory.GetFiles(Local, "*.glb"))
                AssetDatabase.ImportAsset(model.Replace('\\', '/'), ImportAssetOptions.ForceSynchronousImport | ImportAssetOptions.ForceUpdate);

            Legionary soldier = MakeSoldier();
            Terrain terrain = LabLandscape.Create(out GameObject woodland);
            GameObject pairedFloor = LabLandscape.PairedFloor();
            var view = new GameObject("Evaluation Camera").AddComponent<Camera>();
            view.gameObject.tag = "MainCamera";
            view.nearClipPlane = 0.06f;
            view.farClipPlane = 125f;
            view.backgroundColor = new Color(0.54f, 0.66f, 0.74f);
            view.clearFlags = CameraClearFlags.SolidColor;
            var lab = new GameObject("Evaluation Lab").AddComponent<Lab>();
            lab.soldierPrefab = soldier;
            lab.view = view;
            lab.terrain = terrain;
            lab.woodland = woodland;
            lab.pairedFloor = pairedFloor;

            EditorSceneManager.MarkSceneDirty(SceneManager.GetActiveScene());
            string scene = Generated + "/Evaluation.unity";
            if (!EditorSceneManager.SaveScene(SceneManager.GetActiveScene(), scene))
                throw new BuildFailedException("Unable to save the generated evaluation scene.");
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(scene, true) };
            AssetDatabase.SaveAssets();
            Debug.Log($"Generated {scene}. Terrain {terrain.terrainData.size}, humanoid equipment and motions ready for Player validation.");
        }

        public static void Windows()
        {
            if (!BuildPipeline.IsBuildTargetSupported(BuildTargetGroup.Standalone, BuildTarget.StandaloneWindows64))
                throw new BuildFailedException("Windows x64 Player support is unavailable for this Editor.");
            Generate();
            string output = Path.GetFullPath(Lab.Option("-sentinelOutput", "Build/" + Product + ".exe"));
            Directory.CreateDirectory(Path.GetDirectoryName(output));
            BuildOptions flags = Lab.Flag("-sentinelDevelopment") ? BuildOptions.Development : BuildOptions.None;
            var result = BuildPipeline.BuildPlayer(new BuildPlayerOptions {
                target = BuildTarget.StandaloneWindows64, locationPathName = output, options = flags,
                scenes = new[] { Generated + "/Evaluation.unity" },
            });
            if (result.summary.result != BuildResult.Succeeded)
                throw new BuildFailedException($"{result.summary.result}: {result.summary.totalErrors} errors");
            Debug.Log($"SENTINEL_BUILD_OK {output} ({result.summary.totalTime.TotalSeconds:F2}s)");
        }

        private static void ConfigureSettings()
        {
            PlayerSettings.productName = Product;
            PlayerSettings.companyName = "Sentinel";
            PlayerSettings.bundleVersion = "1.0.0";
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.defaultScreenWidth = 1600;
            PlayerSettings.defaultScreenHeight = 900;
            PlayerSettings.fullScreenMode = FullScreenMode.Windowed;
            PlayerSettings.resizableWindow = true;
            PlayerSettings.enableFrameTimingStats = true;
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Standalone, ScriptingImplementation.Mono2x);
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.StandaloneWindows64, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.StandaloneWindows64, new[] { GraphicsDeviceType.Direct3D11 });
            int medium = Array.IndexOf(QualitySettings.names, "Medium");
            if (medium >= 0) QualitySettings.SetQualityLevel(medium, false);
            QualitySettings.vSyncCount = 0;
            QualitySettings.pixelLightCount = 1;
            QualitySettings.lodBias = 1f;
        }

        private static void ConfigureUrp()
        {
            var renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
            AssetDatabase.CreateAsset(renderer, Generated + "/Renderer.asset");
            var pipeline = UniversalRenderPipelineAsset.Create(renderer);
            var serialized = new SerializedObject(pipeline);
            serialized.FindProperty("m_AdditionalLightsRenderingMode").intValue = (int)LightRenderingMode.Disabled;
            serialized.FindProperty("m_SoftShadowsSupported").boolValue = true;
            serialized.ApplyModifiedPropertiesWithoutUndo();
            pipeline.renderScale = 1f;
            pipeline.shadowDistance = 32f;
            pipeline.shadowCascadeCount = 2;
            pipeline.msaaSampleCount = 2;
            pipeline.mainLightShadowmapResolution = 1024;
            pipeline.supportsCameraDepthTexture = false;
            pipeline.supportsCameraOpaqueTexture = false;
            pipeline.useSRPBatcher = true;
            AssetDatabase.CreateAsset(pipeline, Generated + "/MediumURP.asset");
            GraphicsSettings.defaultRenderPipeline = pipeline;
            QualitySettings.renderPipeline = pipeline;
        }

        private static Legionary MakeSoldier()
        {
            GameObject roman = Object.Instantiate(Required<GameObject>("Roman.glb"));
            roman.name = "Roman Heavy V2";
            foreach (Animation legacy in roman.GetComponentsInChildren<Animation>(true))
                Object.DestroyImmediate(legacy);
            foreach (Animator previous in roman.GetComponentsInChildren<Animator>(true))
                Object.DestroyImmediate(previous);

            LabMotion motion = new LabMotion(roman.transform);
            Avatar avatar = motion.MakeAvatar("Roman");
            var animator = roman.AddComponent<Animator>();
            animator.avatar = avatar;
            animator.applyRootMotion = false;
            animator.cullingMode = AnimatorCullingMode.AlwaysAnimate;
            var walk = AssetDatabase.LoadAllAssetsAtPath(Local + "/Roman.glb").OfType<AnimationClip>()
                .SingleOrDefault(clip => clip.name == "walking_2_inplace");
            if (walk == null)
                throw new BuildFailedException("The GLB importer did not expose the original walking_2_inplace clip.");
            animator.runtimeAnimatorController = motion.MakeController(avatar, walk, Required<TextAsset>("M22.json"));
            VerifyRetargeting(animator.runtimeAnimatorController);

            var skin = roman.GetComponentsInChildren<SkinnedMeshRenderer>().Single(mesh =>
                mesh.sharedMesh.GetBlendShapeIndex("Grip_Left") >= 0 && mesh.sharedMesh.GetBlendShapeIndex("Grip_Right") >= 0);
            if (skin.bones.Length != 28)
                throw new BuildFailedException($"Imported skin has {skin.bones.Length} joints, expected 28.");
            // Bounds include the full stride, the sword swing and the naturally swinging elbows.
            skin.localBounds = new Bounds(skin.localBounds.center, skin.localBounds.size + new Vector3(.65f, .35f, .65f));
            var shield = Mount("Scutum.glb", motion.Joint("LeftHand"),
                new Vector3(.0276f, .0456f, .0275f), new Vector3(3.6f, 49f, 168.6f), .95f, false);
            var sword = Mount("Gladius.glb", motion.Joint("RightHand"),
                new Vector3(-.02372309f, .07070489f, .0273626f), new Vector3(-55.4f, 37.7f, 82.6f), 1f, true);
            Rig rig = MakeShieldRig(roman, motion);
            var legionary = roman.AddComponent<Legionary>();
            legionary.Configure(animator, shield, sword, skin, rig);
            GameObject prefab = PrefabUtility.SaveAsPrefabAsset(roman, Generated + "/Roman.prefab");
            Object.DestroyImmediate(roman);
            if (prefab == null)
                throw new BuildFailedException("Unable to save the legionary prefab.");
            return prefab.GetComponent<Legionary>();
        }

        private static void VerifyRetargeting(RuntimeAnimatorController controller)
        {
            var target = Object.Instantiate(Required<GameObject>("Lusitanian.glb"));
            target.name = "Lusitanian retarget check";
            var graph = PlayableGraph.Create("Sentinel retarget check");
            try
            {
                foreach (Animator previous in target.GetComponentsInChildren<Animator>(true))
                    Object.DestroyImmediate(previous);
                Avatar avatar = new LabMotion(target.transform).MakeAvatar("Lusitanian");
                Animator retarget = target.AddComponent<Animator>();
                retarget.avatar = avatar;
                retarget.applyRootMotion = false;
                var clip = controller.animationClips.Single(motion => motion.name == "Running");
                var output = AnimationPlayableOutput.Create(graph, "Retarget output", retarget);
                var playable = AnimationClipPlayable.Create(graph, clip);
                output.SetSourcePlayable(playable);
                graph.SetTimeUpdateMode(DirectorUpdateMode.Manual);
                graph.Play();
                graph.Evaluate(0f);
                Transform leg = retarget.GetBoneTransform(HumanBodyBones.LeftLowerLeg);
                Quaternion first = leg.localRotation;
                graph.Evaluate(0.25f);
                float delta = Quaternion.Angle(first, leg.localRotation);
                if (delta < 1f)
                    throw new BuildFailedException("The Roman run clip did not animate the second Humanoid Avatar.");
                Debug.Log($"SENTINEL_RETARGET_OK Lusitanian left lower leg changed {delta:F2} degrees.");
            }
            finally
            {
                graph.Destroy();
                Object.DestroyImmediate(target);
            }
        }

        private static GameObject Mount(string asset, Transform hand, Vector3 position, Vector3 angles, float scale, bool fromY)
        {
            var item = Object.Instantiate(Required<GameObject>(asset), hand);
            item.name = Path.GetFileNameWithoutExtension(asset);
            // M4.1F expresses pitch/yaw/roll in Godot YXZ and uses a +Z equipment socket.
            Quaternion basis = Quaternion.AngleAxis(angles.y, Vector3.up)
                             * Quaternion.AngleAxis(angles.x, Vector3.right)
                             * Quaternion.AngleAxis(angles.z, Vector3.forward);
            if (fromY) basis *= Quaternion.AngleAxis(90, Vector3.right);
            item.transform.SetLocalPositionAndRotation(LabMotion.FromGltf(position), LabMotion.FromGltf(basis));
            item.transform.localScale = Vector3.one * scale;
            return item;
        }

        private static Rig MakeShieldRig(GameObject character, LabMotion motion)
        {
            RigBuilder builder = character.AddComponent<RigBuilder>();
            Transform controls = new GameObject("Shield IK").transform;
            controls.SetParent(character.transform, false);
            Rig rig = controls.gameObject.AddComponent<Rig>();
            rig.weight = 0f;
            var ik = controls.gameObject.AddComponent<TwoBoneIKConstraint>();
            Transform shoulder = motion.Joint("LeftArm");
            Transform elbow = motion.Joint("LeftForeArm");
            Transform hand = motion.Joint("LeftHand");
            var target = new GameObject("Shield guard target").transform;
            target.SetParent(controls, false);
            target.localPosition = new Vector3(-.28f, 1.24f, .42f);
            var hint = new GameObject("Shield elbow hint").transform;
            hint.SetParent(controls, false);
            hint.localPosition = new Vector3(-.63f, 1.02f, .12f);
            var data = ik.data;
            data.root = shoulder;
            data.mid = elbow;
            data.tip = hand;
            data.target = target;
            data.hint = hint;
            data.targetPositionWeight = 1f;
            data.targetRotationWeight = 0f;
            data.hintWeight = .65f;
            ik.data = data;
            builder.layers.Add(new RigLayer(rig));
            return rig;
        }

        internal static T Required<T>(string asset) where T : Object
        {
            var loaded = AssetDatabase.LoadAssetAtPath<T>(Local + "/" + asset);
            if (loaded == null)
                throw new BuildFailedException($"Missing or failed Unity import: {asset}.");
            return loaded;
        }

        private static void ValidateInputs()
        {
            foreach (string input in new[] { "Roman.glb", "Lusitanian.glb", "Scutum.glb", "Gladius.glb", "M22.json", "Provenance.json",
                         "CorkOak.glb", "IberianOak.glb", "Granite.glb", "Heather.glb", "Fern.glb", "Ground.jpg", "GroundNormal.jpg" })
                if (!File.Exists(Local + "/" + input))
                    throw new BuildFailedException($"Run Tools/stage_assets.py first. Missing {input}.");
        }
    }
}
