# tools/golden.ps1 —— 金标生成与差分比较
#
# 前提（-Mode java）：petrel 仓库已完成 `mvn compile`（target/classes 就绪），
#                      本机有 JDK 与 kala 0.85.0 的本地 Maven 仓库。
# 前提（-Mode moon）：MoonBit CLI（src/cmd/petrel）已实现。
#
# 用法：
#   powershell -NoProfile -File tools/golden.ps1 -Mode java   # 用 Java CLI 生成金标
#   powershell -NoProfile -File tools/golden.ps1 -Mode moon   # MoonBit CLI 对金标差分
param(
    [ValidateSet("java", "moon")]
    [string]$Mode = "java",

    [string]$JavaExe = "D:/Applications/jdk-26/bin/java.exe",
    [string]$PetrelRoot = "../petrel",
    [string]$M2 = "C:/Users/TR/.m2/repository"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$ExampleDir = Join-Path $RepoRoot "testdata/example"
$GoldenDir = Join-Path $RepoRoot "testdata/golden"

if ($Mode -eq "java") {
    $cp = @(
        (Join-Path $PetrelRoot "petrel-core/target/classes"),
        (Join-Path $PetrelRoot "petrel-drv/target/classes"),
        "$M2/org/glavo/kala/kala-base/0.85.0/kala-base-0.85.0.jar",
        "$M2/org/glavo/kala/kala-collection/0.85.0/kala-collection-0.85.0.jar",
        "$M2/org/glavo/kala/kala-collection-primitive/0.85.0/kala-collection-primitive-0.85.0.jar",
        "$M2/org/glavo/kala/kala-common/0.85.0/kala-common-0.85.0.jar",
        "$M2/org/jetbrains/annotations/26.1.0/annotations-26.1.0.jar"
    ) -join ";"

    $env:NO_COLOR = "1"
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.Directory]::CreateDirectory($GoldenDir) | Out-Null
    foreach ($src in Get-ChildItem "$ExampleDir/*.pl12") {
        # cmd /c merges stderr into stdout as plain text; CLI may legitimately fail (e.g. import-this)
        $out = & cmd /c "`"$JavaExe`" -cp `"$cp`" club.doki7.petrel.drv.CLIMain `"$($src.FullName)`" 2>&1"
        $code = $LASTEXITCODE
        $golden = Join-Path $GoldenDir ($src.BaseName + ".out")
        $exitFile = Join-Path $GoldenDir ($src.BaseName + ".exit")
        [System.IO.File]::WriteAllLines($golden, $out, $utf8)
        [System.IO.File]::WriteAllText($exitFile, "$code`n", $utf8)
        Write-Host ("golden <- {0} (exit={1}, {2} lines)" -f $src.Name, $code, @($out).Count)
    }
} else {
    $env:NO_COLOR = "1"
    $failures = 0
    foreach ($src in Get-ChildItem "$ExampleDir/*.pl12") {
        $golden = Join-Path $GoldenDir ($src.BaseName + ".out")
        $exitFile = Join-Path $GoldenDir ($src.BaseName + ".exit")
        $expected = ([System.IO.File]::ReadAllLines($golden)) -join "`n"
        $expectedCode = [System.IO.File]::ReadAllText($exitFile).Trim()
        $actual = (& cmd /c "moon run src/cmd/petrel -- 2>&1 `"$($src.FullName)`"") -join "`n"
        if ($actual -ne $expected -or "$LASTEXITCODE" -ne $expectedCode) {
            $failures++
            Write-Host "DIFF: $($src.Name)" -ForegroundColor Red
        } else {
            Write-Host "OK: $($src.Name)" -ForegroundColor Green
        }
    }
    if ($failures -gt 0) { exit 1 }
}
