using System;
using System.Collections.Generic;
using System.Linq;
using UnityEditor;
using UnityEditor.Animations;
using UnityEngine;
using Object = UnityEngine.Object;

namespace Sentinel.UnityEvaluation
{
    internal sealed class LabMotion
    {
        private const float SampleRate = 60f;
        private static readonly (HumanBodyBones Human, string Source)[] Mapping = {
            (HumanBodyBones.Hips, "Hips"), (HumanBodyBones.Spine, "Spine"),
            (HumanBodyBones.Chest, "Spine1"), (HumanBodyBones.UpperChest, "Spine2"),
            (HumanBodyBones.Neck, "Neck"), (HumanBodyBones.Head, "Head"),
            (HumanBodyBones.LeftShoulder, "LeftShoulder"), (HumanBodyBones.LeftUpperArm, "LeftArm"),
            (HumanBodyBones.LeftLowerArm, "LeftForeArm"), (HumanBodyBones.LeftHand, "LeftHand"),
            (HumanBodyBones.RightShoulder, "RightShoulder"), (HumanBodyBones.RightUpperArm, "RightArm"),
            (HumanBodyBones.RightLowerArm, "RightForeArm"), (HumanBodyBones.RightHand, "RightHand"),
            (HumanBodyBones.LeftUpperLeg, "LeftUpLeg"), (HumanBodyBones.LeftLowerLeg, "LeftLeg"),
            (HumanBodyBones.LeftFoot, "LeftFoot"), (HumanBodyBones.LeftToes, "LeftToeBase"),
            (HumanBodyBones.RightUpperLeg, "RightUpLeg"), (HumanBodyBones.RightLowerLeg, "RightLeg"),
            (HumanBodyBones.RightFoot, "RightFoot"), (HumanBodyBones.RightToes, "RightToeBase"),
        };

        [Serializable] public sealed class Library { public Take[] clips; }
        [Serializable] public sealed class Take { public string name; public float length; public Channel[] channels; }
        [Serializable] public sealed class Channel { public string bone; public int kind; public Quaternion[] frames; }

        private readonly Dictionary<string, Transform> bones;
        private readonly SkeletonBone[] rest;
        private readonly Transform root;

        public LabMotion(Transform target)
        {
            root = target;
            Transform[] hierarchy = root.GetComponentsInChildren<Transform>(true);
            bones = hierarchy.Where(b => b.name.StartsWith("mixamorig", StringComparison.Ordinal))
                .ToDictionary(b => b.name.Replace(':', '_'));
            rest = hierarchy.Select(b => new SkeletonBone {
                name = b.name, position = b.localPosition, rotation = b.localRotation, scale = b.localScale,
            }).ToArray();
        }

        public Transform Joint(string name) => bones["mixamorig_" + name];

        public Avatar MakeAvatar(string assetName)
        {
            var description = new HumanDescription {
                human = Mapping.Select(pair => new HumanBone {
                    boneName = Joint(pair.Source).name,
                    humanName = HumanTrait.BoneName[(int)pair.Human],
                    limit = new HumanLimit { useDefaultValues = true },
                }).ToArray(),
                skeleton = rest,
                upperArmTwist = 0.5f, lowerArmTwist = 0.5f, upperLegTwist = 0.5f, lowerLegTwist = 0.5f,
                armStretch = 0.05f, legStretch = 0.05f, feetSpacing = 0.0f,
            };
            Avatar avatar = AvatarBuilder.BuildHumanAvatar(root.gameObject, description);
            if (avatar == null || !avatar.isHuman || !avatar.isValid)
                throw new InvalidOperationException("The GLB hierarchy did not produce a valid Unity Humanoid Avatar.");
            avatar.name = assetName + " Humanoid";
            AssetDatabase.CreateAsset(avatar, LabBuild.Generated + "/" + assetName + "Avatar.asset");
            return avatar;
        }

        internal static Vector3 FromGltf(Vector3 value) => new Vector3(-value.x, value.y, value.z);
        internal static Quaternion FromGltf(Quaternion value) => new Quaternion(value.x, -value.y, -value.z, value.w);

        private void Pose(Take take, int frame)
        {
            foreach (Channel channel in take.channels)
            {
                if (!bones.TryGetValue(channel.bone, out Transform joint)) continue;
                Quaternion value = channel.frames[Mathf.Min(frame, channel.frames.Length - 1)];
                var vector = new Vector3(value.x, value.y, value.z);
                switch (channel.kind)
                {
                    case 1: joint.localPosition = FromGltf(vector); break;
                    case 2: joint.localRotation = FromGltf(value); break;
                    case 3: joint.localScale = vector; break;
                }
            }
        }

        private void Restore()
        {
            Transform[] hierarchy = root.GetComponentsInChildren<Transform>(true);
            for (int i = 0; i < rest.Length; i++)
            {
                hierarchy[i].SetLocalPositionAndRotation(rest[i].position, rest[i].rotation);
                hierarchy[i].localScale = rest[i].scale;
            }
        }

        private AnimationClip Bake(HumanPoseHandler handler, string name, float start, float length, bool loop,
                                   Action<int, float> sample, bool removeTravel)
        {
            Restore();
            var clip = new AnimationClip { name = name, frameRate = SampleRate, legacy = false };
            var pose = new HumanPose { muscles = new float[HumanTrait.MuscleCount] };
            string[] properties = HumanTrait.MuscleName.Concat(new[] {
                "RootT.x", "RootT.y", "RootT.z", "RootQ.x", "RootQ.y", "RootQ.z", "RootQ.w"
            }).ToArray();
            var buffers = properties.Select(_ => new List<Keyframe>()).ToArray();
            Vector3 first = Vector3.zero;
            Vector3 normalizedTravel = Vector3.zero;
            Quaternion previous = Quaternion.identity;
            int samples = Mathf.CeilToInt(length * SampleRate);
            if (removeTravel)
            {
                sample(Mathf.RoundToInt(start * SampleRate), start);
                handler.GetHumanPose(ref pose);
                Vector3 travelStart = pose.bodyPosition;
                sample(Mathf.RoundToInt((start + length) * SampleRate), start + length);
                handler.GetHumanPose(ref pose);
                normalizedTravel = pose.bodyPosition - travelStart;
                normalizedTravel.y = 0f;
                Restore();
            }
            for (int step = 0; step <= samples; step++)
            {
                float time = Mathf.Min(step / SampleRate, length);
                sample(Mathf.RoundToInt((start + time) * SampleRate), start + time);
                handler.GetHumanPose(ref pose);
                if (step == 0) first = pose.bodyPosition;
                for (int muscle = 0; muscle < pose.muscles.Length; muscle++)
                    buffers[muscle].Add(new Keyframe(time, pose.muscles[muscle]));

                Vector3 position = pose.bodyPosition - normalizedTravel * (time / length);
                position.x -= first.x;
                position.z -= first.z;
                Quaternion rotation = pose.bodyRotation;
                if (Quaternion.Dot(rotation, previous) < 0f)
                    rotation = new Quaternion(-rotation.x, -rotation.y, -rotation.z, -rotation.w);
                previous = rotation;
                float[] rootValues = { position.x, position.y, position.z, rotation.x, rotation.y, rotation.z, rotation.w };
                for (int axis = 0; axis < rootValues.Length; axis++)
                    buffers[pose.muscles.Length + axis].Add(new Keyframe(time, rootValues[axis]));
            }
            for (int i = 0; i < properties.Length; i++)
            {
                var curve = new AnimationCurve(buffers[i].ToArray());
                for (int key = 0; key < curve.length; key++)
                {
                    AnimationUtility.SetKeyLeftTangentMode(curve, key, AnimationUtility.TangentMode.Linear);
                    AnimationUtility.SetKeyRightTangentMode(curve, key, AnimationUtility.TangentMode.Linear);
                }
                AnimationUtility.SetEditorCurve(clip, EditorCurveBinding.FloatCurve("", typeof(Animator), properties[i]), curve);
            }
            var settings = AnimationUtility.GetAnimationClipSettings(clip);
            settings.loopTime = loop;
            settings.keepOriginalPositionXZ = true;
            settings.keepOriginalOrientation = true;
            AnimationUtility.SetAnimationClipSettings(clip, settings);
            AssetDatabase.CreateAsset(clip, LabBuild.Generated + "/" + name + ".anim");
            Restore();
            if (!clip.humanMotion)
                throw new InvalidOperationException($"{name} was not recognized as a Humanoid clip.");
            return clip;
        }

        public AnimatorController MakeController(Avatar avatar, AnimationClip walkSource, TextAsset librarySource)
        {
            Library library = JsonUtility.FromJson<Library>(librarySource.text);
            Take Find(string name) => library.clips.Single(clip => clip.name == name && clip.channels.Length > 0);
            using var handler = new HumanPoseHandler(avatar, root);
            AnimationClip TakeClip(string source, string name, bool loop, float start = 0f, float length = 0f, bool travel = false)
            {
                Take take = Find(source);
                return Bake(handler, name, start, length > 0 ? length : take.length, loop,
                    (frame, time) => Pose(take, frame), travel);
            }
            AnimationClip idle = TakeClip("Idle", "Idle", true);
            AnimationClip running = TakeClip("Running", "Running", true, travel: true);
            AnimationClip guard = TakeClip("Combat_Stance", "Guard", true);
            AnimationClip attack = TakeClip("Triple_Combo_Attack_inplace", "Strike", false, length: 1.05f);
            AnimationClip recovery = TakeClip("Triple_Combo_Attack_inplace", "Recovery", false, start: 1.05f, length: 0.26f);
            AnimationClip walk = Bake(handler, "Walking", 0f, walkSource.length, true,
                (frame, time) => walkSource.SampleAnimation(root.gameObject, time), true);

            var controller = AnimatorController.CreateAnimatorControllerAtPath(LabBuild.Generated + "/Roman.controller");
            controller.AddParameter("Speed", AnimatorControllerParameterType.Float);
            controller.AddParameter("Guard", AnimatorControllerParameterType.Float);
            controller.AddParameter("Block", AnimatorControllerParameterType.Bool);
            controller.AddParameter("Attack", AnimatorControllerParameterType.Trigger);
            AnimatorState move = controller.CreateBlendTreeInController("Locomotion", out BlendTree locomotion);
            locomotion.blendParameter = "Speed";
            locomotion.useAutomaticThresholds = false;
            locomotion.AddChild(idle, 0f);
            locomotion.AddChild(walk, 1f);
            locomotion.AddChild(running, 2f);
            move.iKOnFeet = true;
            controller.layers[0].stateMachine.defaultState = move;

            var mask = new AvatarMask { name = "Upper body" };
            for (int i = 0; i < (int)AvatarMaskBodyPart.LastBodyPart; i++)
                mask.SetHumanoidBodyPartActive((AvatarMaskBodyPart)i, false);
            foreach (var active in new[] { AvatarMaskBodyPart.Body, AvatarMaskBodyPart.Head,
                         AvatarMaskBodyPart.LeftArm, AvatarMaskBodyPart.RightArm })
                mask.SetHumanoidBodyPartActive(active, true);
            AssetDatabase.CreateAsset(mask, LabBuild.Generated + "/UpperBody.mask");
            controller.AddLayer("Upper Body");
            var layers = controller.layers;
            layers[1].avatarMask = mask;
            layers[1].defaultWeight = 1f;
            controller.layers = layers;
            AnimatorStateMachine upper = layers[1].stateMachine;

            AnimatorState pass = upper.AddState("Relaxed");
            AnimatorState defensive = upper.AddState("Guard");
            defensive.motion = guard;
            AnimatorState blocking = upper.AddState("Block");
            blocking.motion = guard;
            AnimatorState strike = upper.AddState("Strike");
            strike.motion = attack;
            strike.tag = "Strike";
            AnimatorState recover = upper.AddState("Recovery");
            recover.motion = recovery;
            recover.tag = "Strike";
            foreach (var state in new[] { pass, defensive, blocking, strike, recover })
                state.writeDefaultValues = false;
            upper.defaultState = pass;
            Timed(strike, recover, 0.96f);
            Timed(recover, pass, 0.90f);
            Condition(pass, blocking, AnimatorConditionMode.If, 0, "Block", 0.10f);
            Condition(defensive, blocking, AnimatorConditionMode.If, 0, "Block", 0.10f);
            Condition(pass, defensive, AnimatorConditionMode.Greater, 0.66f, "Guard", 0.17f);
            Condition(defensive, pass, AnimatorConditionMode.Less, 0.47f, "Guard", 0.18f);
            Condition(blocking, pass, AnimatorConditionMode.IfNot, 0, "Block", 0.12f);
            Condition(pass, strike, AnimatorConditionMode.If, 0, "Attack", 0.10f);
            Condition(defensive, strike, AnimatorConditionMode.If, 0, "Attack", 0.10f);
            EditorUtility.SetDirty(controller);
            return controller;
        }

        private static void Timed(AnimatorState from, AnimatorState to, float exitTime)
        {
            var transition = from.AddTransition(to);
            transition.hasExitTime = true;
            transition.exitTime = exitTime;
            transition.hasFixedDuration = true;
            transition.duration = 0.09f;
        }

        private static void Condition(AnimatorState from, AnimatorState to, AnimatorConditionMode mode,
                                      float threshold, string parameter, float duration)
        {
            var transition = from.AddTransition(to);
            transition.hasExitTime = false;
            transition.hasFixedDuration = true;
            transition.duration = duration;
            transition.AddCondition(mode, threshold, parameter);
        }
    }
}
