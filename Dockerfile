# ===============================
#  STAGE 1: Stationeers Dedicated Server (SteamCMD)
# ===============================
FROM steamcmd/steamcmd:latest AS stationeers

# AppID des Dedicated Servers
ENV STEAMAPPID=600760
ENV INSTALL_DIR=/server

RUN mkdir -p $INSTALL_DIR && \
    steamcmd +login anonymous +force_install_dir $INSTALL_DIR +app_update $STEAMAPPID validate +quit

# Die entpackten Daten liegen danach unter:
# /server/rocketstation_DedicatedServer_Data


# ===============================
#  STAGE 2: Asset Extraction via UnityPy
# ===============================
FROM python:3.12-slim AS extractor

RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates && \
    pip install --no-cache-dir UnityPy && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /tools

# Stationeers-Daten aus SteamCMD-Stage übernehmen
COPY --from=stationeers /server/rocketstation_DedicatedServer_Data /data/raw

# ---- Python-Skript für UnityPy ----
RUN mkdir -p /scripts
COPY <<'PYCODE' /scripts/extract_assets.py
import os, json, UnityPy

def extract_assets(input_dir, output_dir):
    os.makedirs(output_dir, exist_ok=True)
    for root, _, files in os.walk(input_dir):
        for file in files:
            if not file.endswith((".assets", ".unity3d")):
                continue
            full_path = os.path.join(root, file)
            print(f"🔍 Extracting from {file}")
            try:
                env = UnityPy.load(full_path)
                for obj in env.objects:
                    try:
                        data = obj.read()
                        out_path = os.path.join(output_dir, f"{obj.type.name}_{obj.path_id}.json")
                        with open(out_path, "w", encoding="utf-8") as f:
                            json.dump(data.__dict__, f, default=str, indent=2)
                    except Exception:
                        pass
            except Exception as e:
                print(f"⚠️ Skipped {file}: {e}")

if __name__ == "__main__":
    extract_assets("/data/raw", "/data/extracted")
PYCODE

# Unity Assets extrahieren
RUN python3 /scripts/extract_assets.py


# ===============================
#  STAGE 3: ILSpy (Dekompilierung)
# ===============================
FROM cincan/ilspy:latest AS ilspy
USER root

COPY --from=extractor /data/extracted /data/extracted
COPY --from=stationeers /server/rocketstation_DedicatedServer_Data /data/raw

WORKDIR /data

RUN DLL=$(find /data/raw -name "Assembly-CSharp.dll" | head -n1) && \
    echo "📦 Found DLL: $DLL" && \
    mkdir -p /data/extracted/decompiled && \
    ilspycmd --outputdir /data/extracted/decompiled "$DLL" || true


# ===============================
#  STAGE 4: Astro Wiki Build
# ===============================
FROM node:22 AS app
WORKDIR /app

RUN corepack enable

COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile

ENV NODE_PATH=/app/node_modules
ENV PNPM_HOME=/app/node_modules/.pnpm

COPY . .

# Übernehme extrahierte Daten aus vorherigen Phasen
COPY --from=ilspy /data/extracted /data/raw

# JSON generieren & Wiki bauen
RUN pnpm run build:data && pnpm run build

EXPOSE 4321
CMD ["pnpm", "start"]
