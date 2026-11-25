import fs from "fs";
import { parseStringPromise } from "xml2js";

const data = {
    version: new Date().toISOString(),
    gases: [],
    materials: [],
    items: [],
    machines: [],
    recipes: []
};

// ---- Parse XMLs ----
const xmlDir = "/data/raw/XML";
if (fs.existsSync(xmlDir)) {
    for (const file of fs.readdirSync(xmlDir)) {
        const xml = fs.readFileSync(`${xmlDir}/${file}`, "utf8");
        const parsed = await parseStringPromise(xml);

        // Autolathe
        if (parsed.GameData?.AutolatheRecipes) {
            for (const entry of parsed.GameData.AutolatheRecipes[0].RecipeData) {
                const item = entry.PrefabName?.[0];
                data.items.push({ id: item, producedBy: "MachineAutolathe" });
                data.recipes.push({
                    id: `Recipe_${item}`,
                    machine: "MachineAutolathe",
                    inputs: Object.fromEntries(
                        Object.entries(entry.Recipe[0]).filter(([k]) => !["Time", "Energy"].includes(k))
                    ),
                    time: Number(entry.Recipe[0].Time?.[0] ?? 0),
                    energy: Number(entry.Recipe[0].Energy?.[0] ?? 0)
                });
            }
        }

        // Furnace
        if (parsed.GameData?.FurnaceRecipes) {
            for (const entry of parsed.GameData.FurnaceRecipes[0].RecipeData) {
                data.items.push({ id: entry.PrefabName?.[0], producedBy: "MachineFurnace" });
            }
        }
    }
}

// ---- Parse C# files for Gas Data ----
const decompiledDir = "/data/raw/decompiled";
if (fs.existsSync(decompiledDir)) {
    for (const file of fs.readdirSync(decompiledDir)) {
        const code = fs.readFileSync(`${decompiledDir}/${file}`, "utf8");
        if (file.includes("GasMixture")) {
            const matches = [...code.matchAll(/Name\s*=\s*"(\w+)".*?MolarMass\s*=\s*([\d.]+)/gs)];
            for (const [, name, mass] of matches) {
                data.gases.push({ id: `Gas${name}`, name, molarMass: Number(mass) });
            }
        }
    }
}

// ---- Save JSON ----
fs.mkdirSync("/app/src/data", { recursive: true });
fs.writeFileSync("/app/src/data/stationeers_full.json", JSON.stringify(data, null, 2));
console.log("✅ stationeers_full.json created.");
