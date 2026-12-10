R="C:/Users/ANDRWG~1/AppData/Local/Temp/claude/s/492750559989/scratchpad/r"
cd "$R/f3"
PS="powershell -NoProfile -ExecutionPolicy Bypass -File"
G="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
rm -rf ../out/s2 && mkdir -p ../out/s2/lt
"$G" --headless --path . --import > ../out/s2/import.log 2>&1
echo "import: errors=$(grep -ac '^ERROR\|SCRIPT ERROR' ../out/s2/import.log) uidwarn=$(grep -ac 'invalid UID' ../out/s2/import.log) tree=$(git status --short | wc -l)"
$PS tools/build_release.ps1 -Preset Validation -SkipImport > ../out/s2/build_val.txt 2>&1; echo "build validation exit=$?"
rm -rf ../out/exp2 && mkdir -p ../out/exp2 && cp dist_validation/* ../out/exp2/
EXE="$(cygpath -w ../out/exp2/Breach_validation.exe)"
$PS tools/validate.ps1 -Set regression -Exe "$EXE" -Out "$R/out/s2/exe_baked" > ../out/s2/exe_baked.txt 2>&1; echo "exe baked exit=$?"
$PS tools/validate.ps1 -Set regression -Out "$R/out/s2/editor_baked" > ../out/s2/editor_baked.txt 2>&1; echo "editor baked exit=$?"
$PS tools/validate.ps1 -Set regression -Level procedural -Out "$R/out/s2/editor_procedural" > ../out/s2/editor_procedural.txt 2>&1; echo "editor procedural exit=$?"
BL="$(cygpath -m $R/f3/validation/baseline/substation_9b/scene_level/golden)"
for i in 1 2 3 4 5; do
 (cd ../out/exp2 && timeout 300 ./Breach_validation.exe -- --autotest --rv_golden --golden="$BL" --shots="$(cygpath -m $R/out/s2/lt/x_$i)" 2>&1 | grep -a "ready in" | sed "s/^/exe baked $i /")
 timeout 300 "$G" --path . -- --autotest --rv_golden --golden="$BL" --shots="$(cygpath -m $R/out/s2/lt/e_$i)" 2>&1 | grep -a "ready in" | sed "s/^/editor baked $i /"
 timeout 300 "$G" --path . -- --autotest --level=procedural --rv_golden --shots="$(cygpath -m $R/out/s2/lt/p_$i)" 2>&1 | grep -a "ready in" | sed "s/^/editor procedural $i /"
done
echo "tree: $(git status --short | wc -l) change(s); head $(git rev-parse --short HEAD)"
$PS tools/build_release.ps1 -Preset Release -SkipImport > ../out/s2/build_rel.txt 2>&1; echo "build release exit=$?"
ls -l dist/BREACH_0.5.1/Breach.exe dist_validation/Breach_validation.exe | awk '{print $5, $9}'
echo "tree after: $(git status --short | wc -l)"
