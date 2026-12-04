using UnityEngine;

namespace Sentinel.UnityEvaluation
{
    public sealed class Crowd : MonoBehaviour
    {
        public static readonly int[] Counts = { 1, 10, 25, 50, 100, 200 };
        public static readonly string[] States = { "idle", "walk", "run", "combat" };
        private static readonly string[] Portuguese = { "Repouso", "Marcha", "Corrida", "Combate" };
        public static string StateLabel(int state, bool portuguese) => (portuguese ? Portuguese : States)[state];

        private Legionary[] members;
        private Vector3[] origins;
        private Terrain terrain;
        private float elapsed;
        public int State { get; private set; }
        public void Setup(Legionary prefab, int count, int state, bool culling, bool paired)
        {
            State = state;
            terrain = paired ? null : Terrain.activeTerrain;
            members = new Legionary[count];
            origins = new Vector3[count];
            int columns = Mathf.Min(16, Mathf.CeilToInt(Mathf.Sqrt(count * 1.33f)));
            int rows = Mathf.CeilToInt((float)count / columns);
            for (int n = 0; n < count; n++)
            {
                Legionary agent = Instantiate(prefab, transform);
                int row = n / columns;
                int width = Mathf.Min(columns, count - row * columns);
                origins[n] = new Vector3(((n % columns) - (width - 1) * 0.5f) * 1.65f,
                                         0f, (row - (rows - 1) * 0.5f) * 1.65f);
                agent.SetPhase((n * 0.618034f) % 1f);
                agent.SetCulling(culling);
                agent.SetDefensive(state == 3);
                members[n] = agent;
            }
            UpdateRoster(0);
        }

        private void Update() => UpdateRoster(Time.deltaTime);

        private void UpdateRoster(float delta)
        {
            float previous = elapsed;
            elapsed += delta;
            float gait = State == 1 ? 1f : State == 2 ? 2f : 0f;
            for (int i = 0; i < members.Length; i++)
            {
                var member = members[i];
                Vector3 position = origins[i];
                float heading = 155f;
                if (gait > 0)
                {
                    float speed = State == 2 ? Legionary.RunSpeed : Legionary.WalkSpeed;
                    float phase = Mathf.Repeat(elapsed * speed, 19.6f);
                    position.z += 4.9f - Mathf.Abs(phase - 9.8f);
                    heading = phase < 9.8f ? 0f : 180f;
                }
                if (terrain != null) position.y = terrain.SampleHeight(position) + terrain.transform.position.y;
                member.transform.SetPositionAndRotation(position, Quaternion.Euler(0f, heading, 0f));
                float a = previous + i * 0.043f, b = elapsed + i * 0.043f;
                bool attack = State == 3 && Mathf.FloorToInt(a / 2.6f) < Mathf.FloorToInt(b / 2.6f);
                bool block = terrain != null && State == 3 && Mathf.Repeat(b, 2.6f) > 1.7f;
                member.Drive(gait, block, attack);
            }
        }
    }
}
