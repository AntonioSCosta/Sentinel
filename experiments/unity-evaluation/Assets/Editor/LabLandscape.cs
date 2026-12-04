using System;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;
using Object = UnityEngine.Object;

namespace Sentinel.UnityEvaluation
{
    internal static class LabLandscape
    {
        private const int Size = 72;
        private const int HeightResolution = 129;
        private const int PaintResolution = 128;
        private const float Base = -1.7f;

        public static Terrain Create(out GameObject woodland)
        {
            var asset = new TerrainData {
                heightmapResolution = HeightResolution, alphamapResolution = PaintResolution, size = new Vector3(Size, 6, Size),
                terrainLayers = new[] {
                    Layer("Earth", new Color(.73f, .60f, .46f), 3.8f),
                    Layer("Understory", new Color(.64f, .74f, .47f), 5.2f),
                }
            };
            var heights = new float[HeightResolution, HeightResolution];
            for (int z = 0; z < HeightResolution; z++)
            for (int x = 0; x < HeightResolution; x++)
            {
                float worldX = x * (float)Size / (HeightResolution - 1) - Size / 2f;
                float worldZ = z * (float)Size / (HeightResolution - 1) - Size / 2f;
                float path = Mathf.Abs(worldX - PathCenter(worldZ));
                float shoulder = Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(2f, 16f, path));
                float hills = Mathf.PerlinNoise(worldX * .05f + 32, worldZ * .065f + 16) * 2.45f;
                float ripples = Mathf.PerlinNoise(worldX * .26f + 20, worldZ * .22f + 20) * .28f;
                float road = Mathf.Sin(worldZ * .17f) * .13f;
                heights[z, x] = (road + shoulder * hills + ripples - Base) / asset.size.y;
            }
            asset.SetHeights(0, 0, heights);

            var paint = new float[PaintResolution, PaintResolution, 2];
            for (int z = 0; z < PaintResolution; z++)
            for (int x = 0; x < PaintResolution; x++)
            {
                float worldX = x * (float)Size / (PaintResolution - 1) - Size / 2f;
                float worldZ = z * (float)Size / (PaintResolution - 1) - Size / 2f;
                float verge = Mathf.Abs(worldX - PathCenter(worldZ));
                verge += (Mathf.PerlinNoise(worldX * .36f + 18, worldZ * .4f + 27) - .5f) * 1.3f;
                float leafy = Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(1.25f, 3.5f, verge));
                paint[z, x, 0] = 1f - leafy;
                paint[z, x, 1] = leafy;
            }
            asset.SetAlphamaps(0, 0, paint);
            AssetDatabase.CreateAsset(asset, LabBuild.Generated + "/Terrain.asset");

            GameObject ground = Terrain.CreateTerrainGameObject(asset);
            ground.name = "Tribola woodland clearing";
            ground.transform.position = new Vector3(-Size / 2f, Base, -Size / 2f);
            Terrain terrain = ground.GetComponent<Terrain>();
            terrain.drawInstanced = true;
            Shader terrainLit = Shader.Find("Universal Render Pipeline/Terrain/Lit");
            if (terrainLit == null) throw new InvalidOperationException("URP Terrain/Lit shader is missing.");
            var material = new Material(terrainLit);
            AssetDatabase.CreateAsset(material, LabBuild.Generated + "/TerrainURP.mat");
            terrain.materialTemplate = material;
            woodland = Scatter(terrain);
            LightScene();
            return terrain;
        }

        private static float PathCenter(float z) => Mathf.Sin(z * .128f) * 1.8f;

        private static TerrainLayer Layer(string name, Color tint, float repeat)
        {
            string normalPath = LabBuild.Local + "/GroundNormal.jpg";
            var normalImporter = (TextureImporter)AssetImporter.GetAtPath(normalPath);
            if (normalImporter.textureType != TextureImporterType.NormalMap)
            {
                normalImporter.textureType = TextureImporterType.NormalMap;
                normalImporter.SaveAndReimport();
            }
            var layer = new TerrainLayer {
                name = name,
                diffuseTexture = LabBuild.Required<Texture2D>("Ground.jpg"),
                normalMapTexture = LabBuild.Required<Texture2D>("GroundNormal.jpg"),
                tileSize = Vector2.one * repeat,
                normalScale = .62f,
                smoothness = .04f,
                diffuseRemapMax = tint
            };
            AssetDatabase.CreateAsset(layer, LabBuild.Generated + "/" + name + ".terrainlayer");
            return layer;
        }

        private static GameObject Scatter(Terrain terrain)
        {
            var props = new GameObject("Woodland").transform;
            var rng = new System.Random(41219);
            var oak = LabBuild.Required<GameObject>("CorkOak.glb");
            var second = LabBuild.Required<GameObject>("IberianOak.glb");
            var stone = LabBuild.Required<GameObject>("Granite.glb");
            var fern = LabBuild.Required<GameObject>("Fern.glb");
            var heather = LabBuild.Required<GameObject>("Heather.glb");
            Place(oak, new Vector3(-8.6f, 0f, .3f), 1.09f, 84f, props, terrain);
            Place(second, new Vector3(10f, 0f, 5f), .93f, 208f, props, terrain);
            for (int i = 0; i < 245; i++)
            {
                float x = Mathf.Lerp(-33f, 33f, (float)rng.NextDouble());
                float z = Mathf.Lerp(-31f, 33f, (float)rng.NextDouble());
                if (Mathf.Abs(x - PathCenter(z)) < (i < 72 ? 4.5f : 2.2f)) continue;
                if (i < 50 && Mathf.Abs(x) < 14f && Mathf.Abs(z) < 15f) continue;
                var source = i < 50 ? (i % 3 == 0 ? oak : second) : i < 75 ? stone : i % 3 == 0 ? fern : heather;
                float scale = Mathf.Lerp(.65f, 1.4f, (float)rng.NextDouble());
                Place(source, new Vector3(x, 0, z), scale, (float)rng.NextDouble() * 360f, props, terrain);
            }
            return props.gameObject;
        }

        public static GameObject PairedFloor()
        {
            var ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
            ground.name = "Paired benchmark floor";
            ground.transform.localScale = Vector3.one * 7.2f;
            var material = new Material(Shader.Find("Universal Render Pipeline/Lit"));
            material.color = new Color(.39f, .32f, .25f);
            material.SetFloat("_Smoothness", .04f);
            AssetDatabase.CreateAsset(material, LabBuild.Generated + "/PairedFloor.mat");
            ground.GetComponent<Renderer>().sharedMaterial = material;
            ground.SetActive(false);
            return ground;
        }

        private static void Place(GameObject source, Vector3 position, float scale, float yaw, Transform parent, Terrain terrain)
        {
            var prop = Object.Instantiate(source, parent);
            prop.name = source.name;
            position.y = terrain.SampleHeight(position) + terrain.transform.position.y;
            prop.transform.SetPositionAndRotation(position, Quaternion.Euler(0, yaw, 0));
            prop.transform.localScale *= scale;
            foreach (Renderer renderer in prop.GetComponentsInChildren<Renderer>())
            {
                renderer.gameObject.isStatic = true;
                foreach (Material material in renderer.sharedMaterials)
                    if (material != null) material.enableInstancing = true;
                if (source.name == "Fern" || source.name == "Heather") renderer.shadowCastingMode = ShadowCastingMode.Off;
            }
        }

        private static void LightScene()
        {
            var sunlight = new GameObject("Afternoon Sun").AddComponent<Light>();
            sunlight.type = LightType.Directional;
            sunlight.color = new Color(1f, .91f, .78f);
            sunlight.intensity = 1.3f;
            sunlight.shadows = LightShadows.Soft;
            sunlight.shadowStrength = .82f;
            sunlight.transform.rotation = Quaternion.Euler(43f, -39f, 0f);
            RenderSettings.sun = sunlight;
            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(.57f, .65f, .74f);
            RenderSettings.ambientEquatorColor = new Color(.46f, .49f, .45f);
            RenderSettings.ambientGroundColor = new Color(.25f, .24f, .20f);
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.ExponentialSquared;
            RenderSettings.fogDensity = .018f;
            RenderSettings.fogColor = new Color(.54f, .66f, .74f);
        }
    }
}
