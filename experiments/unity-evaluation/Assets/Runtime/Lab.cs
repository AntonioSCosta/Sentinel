using System;
using System.Collections;
using UnityEngine;

namespace Sentinel.UnityEvaluation
{
    public sealed class Lab : MonoBehaviour
    {
        public Legionary soldierPrefab;
        public Camera view;
        public GameObject pairedFloor, woodland;
        public Terrain terrain;
        private readonly KeyCode[] amounts = {
            KeyCode.Alpha1, KeyCode.Alpha2, KeyCode.Alpha3, KeyCode.Alpha4, KeyCode.Alpha5, KeyCode.Alpha6
        };
        private int selection;
        private Legionary soldier;
        private Crowd crowd;
        private float yaw, pitch = 11f;
        private int inspection = -1;
        private bool tactical;
        private bool benchmarkMode;
        private bool automated;
        private bool Portuguese => Flag("--pt") || Application.systemLanguage == SystemLanguage.Portuguese;
        public static bool Flag(string option) => Array.IndexOf(Environment.GetCommandLineArgs(), option) >= 0;

        public static string Option(string option, string fallback)
        {
            var args = Environment.GetCommandLineArgs();
            int index = Array.IndexOf(args, option);
            return index >= 0 && index < args.Length - 1 ? args[index + 1] : fallback;
        }

        private IEnumerator Start()
        {
            int medium = Array.IndexOf(QualitySettings.names, "Medium");
            if (medium >= 0) QualitySettings.SetQualityLevel(medium, true);
            QualitySettings.vSyncCount = 0;
            Application.targetFrameRate = -1;
            Screen.SetResolution(1600, 900, FullScreenMode.Windowed);
            Application.runInBackground = true;
            automated = Flag("--benchmark") || Flag("--capture");
            if (Flag("--benchmark"))
            {
                benchmarkMode = true;
                var runner = gameObject.AddComponent<Benchmark>();
                yield return runner.Run(this);
                yield break;
            }
            if (Flag("--capture"))
            {
                yield return Evidence.Record(this);
                yield break;
            }
            SpawnPlayer();
            CaptureCursor(true);
        }

        private void SpawnPlayer()
        {
            soldier = Instantiate(soldierPrefab);
            PositionPlayer(new Vector3(0, 0, -4));
        }

        internal void PositionPlayer(Vector3 position)
        {
            position.y = Terrain.activeTerrain.SampleHeight(position) + Terrain.activeTerrain.transform.position.y;
            soldier.transform.position = position;
        }

        internal void StartCrowd(int amount, int state, bool culling, bool paired = false)
        {
            if (paired)
            {
                terrain.gameObject.SetActive(false);
                woodland.SetActive(false);
                pairedFloor.SetActive(true);
                RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Flat;
                RenderSettings.ambientLight = new Color(.46f, .49f, .45f) * .7f;
                RenderSettings.fog = false;
            }
            if (soldier != null)
            {
                soldier.gameObject.SetActive(false);
                Destroy(soldier.gameObject);
            }
            if (crowd != null)
            {
                crowd.gameObject.SetActive(false);
                Destroy(crowd.gameObject);
            }
            crowd = new GameObject("Crowd").AddComponent<Crowd>();
            crowd.Setup(soldierPrefab, amount, state, culling, paired);
            view.transform.position = new Vector3(0f, 19.5f, -23.5f);
            view.transform.LookAt(new Vector3(0f, 0.7f, 2f));
            view.fieldOfView = 52f;
        }

        private static void CaptureCursor(bool capture)
        {
            Cursor.lockState = capture ? CursorLockMode.Locked : CursorLockMode.None;
            Cursor.visible = !capture;
        }

        private void Update()
        {
            if (automated) return;
            if (Input.GetKeyDown(KeyCode.Escape)) CaptureCursor(Cursor.lockState != CursorLockMode.Locked);
            if (Input.GetKeyDown(KeyCode.F1))
            {
                benchmarkMode = !benchmarkMode;
                if (benchmarkMode) StartCrowd(Crowd.Counts[selection], 0, false);
                else
                {
                    if (crowd != null) Destroy(crowd.gameObject);
                    SpawnPlayer();
                }
            }
            if (benchmarkMode)
            {
                for (int i = 0; i < amounts.Length; i++)
                {
                    if (!Input.GetKeyDown(amounts[i])) continue;
                    selection = i;
                    StartCrowd(Crowd.Counts[selection], crowd.State, false);
                }
                if (Input.GetKeyDown(KeyCode.Tab))
                    StartCrowd(Crowd.Counts[selection], (crowd.State + 1) % Crowd.States.Length, false);
                return;
            }
            if (soldier == null || Cursor.lockState != CursorLockMode.Locked) return;
            if (Input.GetKeyDown(KeyCode.E)) soldier.SetEquipment(!soldier.Equipped);
            if (Input.GetKeyDown(KeyCode.G)) soldier.SetDefensive(!soldier.Defensive);
            if (Input.GetKeyDown(KeyCode.C))
            {
                tactical = !tactical;
                inspection = -1;
            }
            if (Input.GetKeyDown(KeyCode.V))
            {
                tactical = false;
                inspection = inspection == 2 ? -1 : inspection + 1;
            }

            yaw += Input.GetAxisRaw("Mouse X") * 3f;
            pitch = Mathf.Clamp(pitch - Input.GetAxisRaw("Mouse Y") * 2.4f, -5f, 65f);
            var input = new Vector3(
                (Input.GetKey(KeyCode.D) ? 1f : 0f) - (Input.GetKey(KeyCode.A) ? 1f : 0f),
                0f, (Input.GetKey(KeyCode.W) ? 1f : 0f) - (Input.GetKey(KeyCode.S) ? 1f : 0f));
            Vector3 direction = Quaternion.Euler(0, yaw, 0) * Vector3.ClampMagnitude(input, 1f);
            bool moving = direction.sqrMagnitude > 0.01f;
            bool running = Input.GetKey(KeyCode.LeftShift) || Input.GetKey(KeyCode.RightShift);
            bool block = Input.GetMouseButton(1);
            if (moving)
            {
                Quaternion target = Quaternion.LookRotation(direction);
                soldier.transform.rotation = Quaternion.RotateTowards(soldier.transform.rotation, target, 540 * Time.deltaTime);
                Vector3 position = soldier.transform.position + direction * (running ? Legionary.RunSpeed : Legionary.WalkSpeed) * Time.deltaTime;
                position.x = Mathf.Clamp(position.x, -29, 29);
                position.z = Mathf.Clamp(position.z, -28, 29);
                PositionPlayer(position);
            }
            soldier.Drive(moving ? (running ? 2f : 1f) : 0f, block, Input.GetMouseButtonDown(0));
        }

        private void LateUpdate()
        {
            if (automated || benchmarkMode || soldier == null) return;
            if (inspection >= 0)
                FrameSoldier(soldier, new[] { 180f, 90f, 0f }[inspection], 3.2f, 11f);
            else if (tactical)
                FrameSoldier(soldier, 0f, 16f, 66f, yaw);
            else
                FrameSoldier(soldier, 0f, 4.6f, pitch, yaw);
        }

        internal void FrameSoldier(Legionary character, float angle, float distance, float incline, float? heading = null)
        {
            float orbit = heading ?? character.transform.eulerAngles.y;
            Vector3 center = character.transform.position + Vector3.up;
            view.transform.rotation = Quaternion.Euler(incline, orbit + angle, 0);
            view.transform.position = center - view.transform.forward * distance;
            view.fieldOfView = 47f;
        }

        internal Legionary CreateEvidencePlayer()
        {
            SpawnPlayer();
            return soldier;
        }

        private void OnGUI()
        {
            if (automated) return;
            string personal = Portuguese
                ? "WASD mover   Shift correr   Rato câmara   E equipamento   G postura\nLMB atacar   RMB bloquear   C vista tática   V frente / perfil / costas   F1 benchmark"
                : "WASD move   Shift run   Mouse camera   E equipment   G stance\nLMB attack   RMB block   C tactical view   V front / side / back   F1 benchmark";
            string collective = Portuguese
                ? "1–6 soldados   Tab estado   F1 regressar à demonstração"
                : "1–6 soldier count   Tab state   F1 return to the demo";
            GUI.Box(new Rect(12, 12, 535, 58), benchmarkMode
                ? $"{collective}\n{Crowd.Counts[selection]} | {Crowd.StateLabel(crowd.State, Portuguese)}" : personal);
        }
    }
}
