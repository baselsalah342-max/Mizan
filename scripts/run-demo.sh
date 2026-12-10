#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dotnet build --nologo
runtime=dotnet
if [[ $(dotnet --list-runtimes) != *"Microsoft.AspNetCore.App 10."* ]]; then
    runtime="${MIZAN_DOTNET_ROOT:-$HOME/.local/share/mizan-dotnet}/dotnet"
    if [[ ! -x "$runtime" ]]; then
        echo 'Install the ASP.NET Core 10 runtime, or set MIZAN_DOTNET_ROOT to its installation directory.' >&2
        exit 1
    fi
fi
export ASPNETCORE_ENVIRONMENT=Development
exec "$runtime" bin/Debug/net10.0/Mizan.dll --urls "${MIZAN_URLS:-http://localhost:5100}"
