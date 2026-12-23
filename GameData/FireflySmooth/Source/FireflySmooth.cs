using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using HarmonyLib;
using UnityEngine;

[assembly: AssemblyVersion("1.0.0.0")]
[assembly: KSPAssemblyDependency("Firefly", 1, 0)]

namespace FireflySmooth
{
    // Gives Firefly a smoothed version of its glow shader. Only the shader is replaced: Firefly's own files stay
    // untouched and its materials, textures and settings are used as they are. Delete this folder to go back.
    [KSPAddon(KSPAddon.Startup.Instantly, true)]
    public class Loader : MonoBehaviour
    {
        const string Smooth = "GameData/FireflySmooth/Assets/fireflysmooth.shader.ksp";
        const string ShaderName = "Firefly/Firefly";
        static Shader smooth; internal static bool on = true; internal static string state = "Firefly was not found"; static string PathName => KSPUtil.ApplicationRootPath + "GameData/FireflySmooth/PluginData/settings.cfg";
        internal static void Save() { Directory.CreateDirectory(Path.GetDirectoryName(PathName)); var n = new ConfigNode(); n.AddValue("on", on); n.Save(PathName); }
        // runs each time Firefly has loaded its shaders, just before it puts one on its glow material
        static void Swap(Firefly.AssetLoader __instance)
        {
            if (!on) return;
            try
            {
                if (smooth == null)
                {
                    var b = AssetBundle.LoadFromFile(KSPUtil.ApplicationRootPath + Smooth); if (b == null) { Fail("the shader file could not be read"); return; }
                    foreach (Shader s in b.LoadAllAssets<Shader>()) if (s.name == ShaderName) smooth = s;
                    b.Unload(false);
                }
                if (smooth == null || !smooth.isSupported) { smooth = null; Fail("the shader does not work here"); return; }
                if (!__instance.loadedShaders.ContainsKey(ShaderName)) { Fail("Firefly's own shader was not loaded"); return; }
                __instance.loadedShaders[ShaderName] = smooth; Log("smooth shader in use");
            }
            catch (Exception e) { Fail("error: " + e.Message); }
        }
        static void Fail(string s) { state = s; Log(s + ": not used"); }
        // Firefly reads its shaders again and builds the glow of every craft anew
        internal static string Reload()
        {
            var a = Firefly.AssetLoader.Instance; if (a is null) return "It will apply after a restart.";   // Unity calls it gone after the main menu, but it still works
            try { var l = new List<Firefly.AtmoFxModule>(); if (HighLogic.LoadedSceneIsFlight) foreach (Vessel v in FlightGlobals.VesselsLoaded) foreach (VesselModule m in v.vesselModules) if (m is Firefly.AtmoFxModule x) { x.ReloadVessel(); l.Add(x); } a.ReloadAssets(); Log("glow is now " + (on ? "smooth" : "Firefly's own") + ", craft: " + l.Count); return a.allAssetsLoaded ? "" : "Firefly could not load the shaders."; }
            catch (Exception e) { Log("switch failed: " + e); return "The switch failed; it will apply after a restart."; }
        }

        void Awake()
        {
            var c = File.Exists(PathName) ? ConfigNode.Load(PathName) : null; if (c != null) c.TryGetValue("on", ref on);
            try
            {
                Version v = typeof(Firefly.AssetLoader).Assembly.GetName().Version;
                if (v.Major != 1 || v.Minor != 0 || v.Build != 6) { state = "made for Firefly 1.0.6, found " + v.ToString(3); Log(state + ": not used"); return; }
                if (SystemInfo.graphicsDeviceType != UnityEngine.Rendering.GraphicsDeviceType.Direct3D11) { state = "needs Direct3D 11"; Log(state + ": not used"); return; }
                if (!File.Exists(KSPUtil.ApplicationRootPath + Smooth)) { state = "a file of this mod is missing"; Log("bundle is missing: not used"); return; }
                new Harmony("local.fireflysmooth").Patch(AccessTools.Method(typeof(Firefly.AssetLoader), "InitAssets"), prefix: new HarmonyMethod(typeof(Loader), nameof(Swap)));
                state = ""; Log("ready");
            }
            catch (Exception e) { Log("not used: " + e); }
        }

        static void Log(string s) { Debug.Log("[FireflySmooth] " + s); }
    }
}
