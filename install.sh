#!/usr/bin/env bash
set -e

INSTALL_DIR="$HOME/.probe"
BIN_PATH="/usr/local/bin/probe"

echo "[*] Initializing OMNIDNS PROBE installer..."

if command -v apt-get >/dev/null 2>&1; then
    echo "[*] Installing system dependencies (python3-venv, python3-pip)..."
    sudo apt-get update -qq
    sudo apt-get install -y -qq python3-venv python3-pip
fi

mkdir -p "$INSTALL_DIR"
cat << 'PYEOF' > "$INSTALL_DIR/probe.py"
import sys
import concurrent.futures
import dns.resolver
from rich.console import Console
from rich.table import Table
from rich.panel import Panel

console = Console()

DNS_SERVERS = [
    ("Cloudflare (Global)", "1.1.1.1"),
    ("Google (US)", "8.8.8.8"),
    ("Quad9 (Switzerland)", "9.9.9.9"),
    ("OpenDNS (US)", "208.67.222.222"),
    ("AdGuard (Global)", "94.140.14.14"),
    ("CleanBrowsing (US)", "185.228.168.9"),
    ("Level3 (US)", "4.2.2.1"),
    ("Comodo Secure (US)", "8.26.56.26"),
    ("ControlD (Global)", "76.76.2.0"),
]

def query_dns(server_info, domain, record_type):
    name, ip = server_info
    resolver = dns.resolver.Resolver(configure=False)
    resolver.nameservers = [ip]
    resolver.timeout = 3
    resolver.lifetime = 3
    try:
        answers = resolver.resolve(domain, record_type)
        results = [rdata.to_text() for rdata in answers]
        return name, ip, "\n".join(results), "[green]OK[/green]"
    except dns.resolver.NXDOMAIN:
        return name, ip, "Not found", "[red]NXDOMAIN[/red]"
    except dns.resolver.NoAnswer:
        return name, ip, "No record", "[yellow]EMPTY[/yellow]"
    except Exception:
        return name, ip, "Timeout / Failed", "[red]FAIL[/red]"

def main():
    if len(sys.argv) < 2:
        console.print("[bold yellow]Usage:[/bold yellow] probe <domain> [record_type]")
        console.print("Example: probe facebook.com A")
        sys.exit(1)

    domain = sys.argv[1]
    record_type = sys.argv[2].upper() if len(sys.argv) > 2 else "A"

    console.print(Panel(f"[bold cyan]OMNIDNS PROBE :: MULTI-NODE TELEMETRY[/bold cyan]\nTarget: [bold]{domain}[/bold] | Record: [bold]{record_type}[/bold]", expand=False))

    table = Table(show_header=True, header_style="bold magenta", expand=True)
    table.add_column("Provider", style="cyan", no_wrap=True)
    table.add_column("Resolver", style="dim", no_wrap=True)
    table.add_column("Record Result", style="white", overflow="fold")
    table.add_column("Status", justify="center", no_wrap=True)

    with console.status("[bold green]Querying global DNS resolvers...[/bold green]", spinner="dots"):
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(DNS_SERVERS)) as executor:
            futures = [executor.submit(query_dns, srv, domain, record_type) for srv in DNS_SERVERS]
            for future in concurrent.futures.as_completed(futures):
                name, ip, result, status = future.result()
                table.add_row(name, ip, result, status)

    console.print(table)

if __name__ == "__main__":
    main()
PYEOF

echo "[*] Setting up isolated Python environment..."
python3 -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/pip" install --quiet --upgrade pip
"$INSTALL_DIR/venv/bin/pip" install --quiet dnspython rich

echo "[*] Registering global command 'probe'..."
sudo tee "$BIN_PATH" > /dev/null << BINEOF
#!/usr/bin/env bash
exec "$INSTALL_DIR/venv/bin/python" "$INSTALL_DIR/probe.py" "\$@"
BINEOF
sudo chmod +x "$BIN_PATH"

echo ""
echo "[+] OMNIDNS PROBE installed successfully!"
echo "    Run: probe facebook.com"
