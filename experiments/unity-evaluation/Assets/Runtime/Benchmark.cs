using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using Unity.Profiling;
using UnityEngine;
using Process = System.Diagnostics.Process;
using Stopwatch = System.Diagnostics.Stopwatch;

namespace Sentinel.UnityEvaluation
{
    public sealed class Benchmark : MonoBehaviour
    {
        private static readonly CultureInfo Culture = CultureInfo.InvariantCulture;
        private struct Row
        {
            public double frame, cpu, gpu, draws, tris, ram, unityGraphics, animation;
            public string ToCsv() => string.Join(",", new[] { frame, cpu, gpu, draws, tris, ram, unityGraphics, animation }.Select(CsvValue));
        }

        private sealed class Counter : IDisposable
        {
            private ProfilerRecorder recorder;
            public Counter(ProfilerCategory category, string name, ProfilerRecorderOptions options)
            {
                try { recorder = ProfilerRecorder.StartNew(category, name, 1, options); }
                catch (ArgumentException) { }
                catch (InvalidOperationException) { }
            }
            public double Last => recorder.Valid && recorder.Count > 0 ? recorder.LastValue : double.NaN;
            public void Dispose() => recorder.Dispose();
        }

        public IEnumerator Run(Lab lab)
        {
            string target = Path.GetFullPath(Lab.Option("--output", Path.Combine(Application.persistentDataPath, "Benchmarks")));
            Directory.CreateDirectory(target);
            string profile = Lab.Option("--profile", "baseline");
            if (profile != "baseline" && profile != "culling")
                throw new ArgumentException("Expected --profile baseline or --profile culling.");
            bool culling = profile == "culling";
            bool paired = Lab.Flag("--paired");
            using var memory = Process.GetCurrentProcess();
            var timer = Stopwatch.StartNew();
            var timing = new FrameTiming[1];
            using var draws = new Counter(ProfilerCategory.Render, "Draw Calls Count", ProfilerRecorderOptions.Default);
            using var tris = new Counter(ProfilerCategory.Render, "Triangles Count", ProfilerRecorderOptions.Default);
            using var graphics = new Counter(ProfilerCategory.Memory, "Gfx Used Memory", ProfilerRecorderOptions.Default);
            using var animation = new Counter(ProfilerCategory.Animation, "Animator.Update", ProfilerRecorderOptions.Default);
            var results = new List<string> {
                "count,state,profile,frames,fps,p50_ms,p95_ms,p99_ms,cpu_p50_ms,gpu_p50_ms,draw_calls_mean,triangles_mean,private_ram_peak_mib,unity_graphics_peak_mib,animator_update_p50_ms,crowd_ready_ms"
            };

            yield return new WaitForEndOfFrame();
            File.WriteAllText(Path.Combine(target, "setup.txt"), string.Join("\n", new[] {
                $"unity={Application.unityVersion}", $"build={Application.version}", $"development={Debug.isDebugBuild}",
                $"os={SystemInfo.operatingSystem}", $"cpu={SystemInfo.processorType}", $"system_ram_mib={SystemInfo.systemMemorySize}",
                $"gpu={SystemInfo.graphicsDeviceName}", $"graphics_api={SystemInfo.graphicsDeviceType}",
                $"detected_vram_capacity_mib={SystemInfo.graphicsMemorySize}", $"resolution={Screen.width}x{Screen.height}",
                $"vsync={QualitySettings.vSyncCount}", $"target_fps={Application.targetFrameRate}",
                $"quality={QualitySettings.names[QualitySettings.GetQualityLevel()]}", $"profile={profile}", $"variant={(paired ? "paired" : "woodland")}", "warmup_seconds=5", "sample_seconds=15",
                "unity_graphics_is_allocator_usage_not_process_vram=true", "empty_values=unavailable",
                "ready_ms=population_spawn_to_first_completed_render", "ram=Windows_process_private_bytes",
                "cpu_gpu=Unity_FrameTimingManager", "animation=Animator.Update_marker_only"
            }) + "\n");
            if (Screen.width != 1600 || Screen.height != 900 || QualitySettings.vSyncCount != 0)
                throw new InvalidOperationException("Benchmark requires the requested 1600x900 window with VSync off.");

            foreach (int count in Crowd.Counts)
            {
                for (int state = 0; state < Crowd.States.Length; state++)
                {
                    timer.Restart();
                    lab.StartCrowd(count, state, culling, paired);
                    yield return new WaitForEndOfFrame();
                    double ready = timer.Elapsed.TotalMilliseconds;
                    for (double until = Time.realtimeSinceStartupAsDouble + 5.0; Time.realtimeSinceStartupAsDouble < until;)
                        yield return null;

                    var rows = new List<Row>(8192);
                    var completion = new WaitForEndOfFrame();
                    FrameTimingManager.CaptureFrameTimings();
                    yield return completion;
                    double last = Time.realtimeSinceStartupAsDouble;
                    double end = last + 15.0;
                    double ram = double.NaN, lastMemory = 0;
                    do
                    {
                        FrameTimingManager.CaptureFrameTimings();
                        yield return null;
                        yield return completion;
                        double now = Time.realtimeSinceStartupAsDouble;
                        if (now >= lastMemory + 0.5)
                        {
                            memory.Refresh();
                            ram = memory.PrivateMemorySize64 / 1048576d;
                            lastMemory = now;
                        }
                        bool hasTiming = FrameTimingManager.GetLatestTimings(1, timing) > 0;
                        rows.Add(new Row {
                            frame = (now - last) * 1000d,
                            cpu = hasTiming ? PositiveOrMissing(timing[0].cpuFrameTime) : double.NaN,
                            gpu = hasTiming ? PositiveOrMissing(timing[0].gpuFrameTime) : double.NaN,
                            draws = draws.Last, tris = tris.Last, ram = ram, unityGraphics = graphics.Last / 1048576d,
                            animation = PositiveOrMissing(animation.Last / 1e6)
                        });
                        last = now;
                    } while (last < end);

                    string name = Crowd.States[state];
                    var rowsFile = new List<string>(rows.Count + 1) {
                        "frame_ms,cpu_ms,gpu_ms,draw_calls,triangles,private_ram_mib,unity_graphics_mib,animator_update_ms"
                    };
                    rowsFile.AddRange(rows.Select(row => row.ToCsv()));
                    File.WriteAllLines(Path.Combine(target, $"{profile}-{count}-{name}.csv"), rowsFile);

                    double[] frames = Values(rows, row => row.frame);
                    double[] metrics = {
                        rows.Count, 1000 * frames.Length / frames.Sum(),
                        Percentile(frames, .5), Percentile(frames, .95), Percentile(frames, .99),
                        Percentile(Values(rows, row => row.cpu), .5), Percentile(Values(rows, row => row.gpu), .5),
                        Average(Values(rows, row => row.draws)), Average(Values(rows, row => row.tris)),
                        Percentile(Values(rows, row => row.ram), 1), Percentile(Values(rows, row => row.unityGraphics), 1),
                        Percentile(Values(rows, row => row.animation), .5), ready
                    };
                    results.Add($"{count},{name},{profile}," + string.Join(",", metrics.Select(CsvValue)));
                    File.WriteAllLines(Path.Combine(target, "summary.csv"), results);
                    Debug.Log($"Benchmark completed {count} {name} {profile} ({rows.Count} frames)");
                }
            }
            File.WriteAllText(Path.Combine(target, "complete.txt"), "24 scenarios\n");
            Application.Quit(0);
        }

        private static double PositiveOrMissing(double value) => value > 0 ? value : double.NaN;
        private static string CsvValue(double value) => double.IsNaN(value) ? "" : value.ToString("0.###", Culture);
        private static double[] Values(IEnumerable<Row> rows, Func<Row, double> selector) =>
            rows.Select(selector).Where(x => !double.IsNaN(x)).OrderBy(x => x).ToArray();
        private static double Average(double[] values) => values.Length == 0 ? double.NaN : values.Average();
        private static double Percentile(double[] values, double percentile) =>
            values.Length == 0 ? double.NaN : values[Math.Max(0, (int)Math.Ceiling(values.Length * percentile) - 1)];
    }
}
