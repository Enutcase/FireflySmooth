using System; using System.IO; using UnityEngine; using ModPanel;
namespace FireflySmooth
{
    [KSPAddon(KSPAddon.Startup.MainMenu, true)]
    class Menu : Panel
    {
        protected override int Slot => 2; protected override string Title => "Firefly Smooth"; protected override string Folder => "FireflySmooth"; string said = "";
        protected override void Save() { Loader.Save(); }
        protected override float Picture(float x, float y) { float u = (x + y) * 0.7071f, w = (x - y) * 0.7071f; float head = new Vector2(u + 0.52f, w).magnitude, d = Mathf.Abs(w) - Mathf.Lerp(0.36f, 0.02f, Mathf.InverseLerp(-0.5f, 1.05f, u)); float body = head < 0.36f || u > -0.52f && u < 1.05f && d < 0 ? 1 : 0; return head < 0.18f ? 0 : Mathf.Max(body, head > 0.47f && head < 0.57f && u < -0.45f ? 1 : 0); }
        protected override void Page(int tab)
        {
            bool can = Loader.state == ""; bool was = Loader.on; Loader.on = Kit.Switch("Smooth plasma glow", Loader.on, Loader.on ? "On. No triangles or bright patches in the re-entry glow." : "Off. Firefly draws its own glow.", can);
            if (was != Loader.on) said = Loader.Reload(); if (!can) Kit.Note("Not in use: " + Loader.state); else if (said != "") Kit.Note(said);
            Kit.Line(); Kit.Note("Changes only how the glow is drawn. Strength, length and colours are in Firefly's own menu, the comet button.");
        }
    }
}
