using UnityEngine;
using UnityEngine.Animations.Rigging;

namespace Sentinel.UnityEvaluation
{
    public sealed class Legionary : MonoBehaviour
    {
        private static readonly int Speed = Animator.StringToHash("Speed");
        private static readonly int Guard = Animator.StringToHash("Guard");
        private static readonly int Block = Animator.StringToHash("Block");
        private static readonly int Attack = Animator.StringToHash("Attack");

        public const float WalkSpeed = 0.97f;
        public const float RunSpeed = 4.62f;
        [SerializeField] private Animator animator;
        [SerializeField] private GameObject shield, sword;
        [SerializeField] private Rig shieldRig;
        [SerializeField] private SkinnedMeshRenderer body;
        private int leftGrip, rightGrip;
        private float guardWeight;
        public bool Equipped { get; private set; }
        public bool Defensive { get; private set; }

        public void Configure(Animator controller, GameObject scutum, GameObject gladius,
                              SkinnedMeshRenderer skin, Rig rig)
        {
            animator = controller;
            shield = scutum;
            sword = gladius;
            body = skin;
            shieldRig = rig;
        }

        private void Awake()
        {
            leftGrip = body.sharedMesh.GetBlendShapeIndex("Grip_Left");
            rightGrip = body.sharedMesh.GetBlendShapeIndex("Grip_Right");
            SetEquipment(true);
        }

        public void SetEquipment(bool equipped)
        {
            Equipped = equipped;
            shield.SetActive(equipped);
            sword.SetActive(equipped);
            body.SetBlendShapeWeight(leftGrip, equipped ? 100f : 0f);
            body.SetBlendShapeWeight(rightGrip, equipped ? 100f : 0f);
            if (!equipped)
            {
                animator.ResetTrigger(Attack);
                animator.SetBool(Block, false);
            }
        }

        public void SetDefensive(bool defensive) => Defensive = defensive;

        public void Drive(float gait, bool block, bool attack)
        {
            bool raised = Equipped && block;
            animator.SetFloat(Speed, gait, 0.12f, Time.deltaTime);
            animator.SetBool(Block, raised);
            float target = Equipped && (Defensive || raised) ? 1f : 0f;
            guardWeight = Mathf.MoveTowards(guardWeight, target, Time.deltaTime / 0.22f);
            animator.SetFloat(Guard, guardWeight);
            AnimatorStateInfo action = animator.GetCurrentAnimatorStateInfo(1);
            if (attack && Equipped && !raised && !action.IsTag("Strike"))
                animator.SetTrigger(Attack);
            shieldRig.weight = raised && !action.IsTag("Strike") ? guardWeight : guardWeight * 0.32f;
        }

        public void SetCulling(bool optimized)
        {
            animator.cullingMode = optimized ? AnimatorCullingMode.CullUpdateTransforms : AnimatorCullingMode.AlwaysAnimate;
        }

        public void SetPhase(float phase) => animator.Play("Base Layer.Locomotion", 0, phase);
    }
}
