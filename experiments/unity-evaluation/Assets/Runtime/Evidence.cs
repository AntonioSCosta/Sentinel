using System.Collections;
using System.IO;
using UnityEngine;

namespace Sentinel.UnityEvaluation
{
    internal static class Evidence
    {
        internal static IEnumerator Record(Lab lab)
        {
            string folder = Path.GetFullPath(Lab.Option("--output", Path.Combine(Application.persistentDataPath, "Captures")));
            Directory.CreateDirectory(folder);
            var character = lab.CreateEvidencePlayer();
            character.transform.rotation = Quaternion.identity;
            Time.captureFramerate = 30;
            var ended = new WaitForEndOfFrame();
            string[] labels = { "idle-front", "walk-side", "run-unarmed-back", "run-equipped-side", "defensive-walk", "block-front", "strike-oblique" };
            for (int phase = 0; phase < labels.Length; ++phase)
            {
                float angle = new[] { 180f, 90f, 0f, 90f, 145f, 180f, 135f }[phase];
                character.SetEquipment(phase != 2);
                character.SetDefensive(phase >= 4);
                for (int frame = 0; frame < 60; ++frame)
                {
                    float motion = phase == 1 || phase == 4 ? 1f : phase == 2 || phase == 3 ? 2f : 0f;
                    float speed = motion == 1f ? Legionary.WalkSpeed : motion == 2f ? Legionary.RunSpeed : 0f;
                    var position = new Vector3(0f, 0f, -7f + speed * frame / 30f);
                    lab.PositionPlayer(position);
                    character.Drive(motion, phase == 5, phase == 6 && frame == 18);
                    lab.FrameSoldier(character, angle, 3.9f, 10f);
                    yield return ended;
                    Texture2D image = ScreenCapture.CaptureScreenshotAsTexture();
                    byte[] png = image.EncodeToPNG();
                    Object.Destroy(image);
                    File.WriteAllBytes(Path.Combine(folder, $"frame-{phase * 60 + frame:D04}.png"), png);
                    if (frame == (phase == 6 ? 34 : 43))
                        File.WriteAllBytes(Path.Combine(folder, labels[phase] + ".png"), png);
                    yield return null;
                }
            }
            File.WriteAllText(Path.Combine(folder, "complete.txt"), "420 frames at 30 Hz\n");
            Application.Quit(0);
        }
    }
}
