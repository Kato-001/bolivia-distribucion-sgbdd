<#
  BoliviaDistribucion S.A. - Herramienta de demostracion del SGBDD
  Uso:  .\demo.ps1 <comando> [argumentos]

  ACCESO (solo trabajadores registrados en La Paz, ver docs/PASO_A_PASO.md):
  .\demo.ps1 iniciar [usuario] [clave]    Pide usuario y clave; si esta registrado enciende los 6 nodos
  .\demo.ps1 login [usuario] [clave]      Inicia sesion (dura 8 horas)
  .\demo.ps1 logout                       Cierra la sesion
  .\demo.ps1 quien                        Muestra quien tiene la sesion abierta y su rol
  .\demo.ps1 panel                        Abre la PAGINA WEB de monitoreo (http://localhost:8080)

  .\demo.ps1 encender <nodo|todos>       Enciende nodos: el ADMIN (central) todos, cada operador SOLO el suyo
  .\demo.ps1 apagar <nodo|todos>         Apaga nodos (mismos permisos; los datos se conservan)
  .\demo.ps1 estado                      Contenedores + ventas por nodo (desde La Paz)
  .\demo.ps1 psql <nodo>                  Abre la consola SQL de un nodo
  .\demo.ps1 sql <nodo> "<consulta>"      Ejecuta una consulta en un nodo
  .\demo.ps1 cortar <nodo>                Simula corte de red del nodo
  .\demo.ps1 reconectar <nodo>            Restaura la red del nodo
  .\demo.ps1 venta <nodo>                 Registra una venta LOCAL en ese nodo
  .\demo.ps1 traspaso SC BE 10 5 [pausa]  Traspaso 2PC (origen destino producto cantidad)
  .\demo.ps1 caida-traspaso               Demo automatica: Beni se cae a mitad del 2PC
  .\demo.ps1 stock <producto>             Stock de un producto en los 9 departamentos
  .\demo.ps1 recuperar                    Resuelve transacciones 2PC pendientes
  .\demo.ps1 catalogo <producto> <precio> Cambia un precio en La Paz y muestra la replicacion
  .\demo.ps1 mas-ventas <nodo> <cantidad> Carga MAS ventas de prueba en un nodo (escalabilidad)
  .\demo.ps1 reiniciar                    BORRA todo y vuelve a crear el sistema desde cero
  .\demo.ps1 presentacion [paso]          MODO GUIADO: explica cada paso, lo ejecuta y dice que debe aparecer
  .\demo.ps1 monitor [producto]           PANEL EN VIVO: que nodos estan en linea o caidos (Ctrl+C para salir)

  MODO RED (cada nodo en una computadora distinta, ver docs/PASO_A_PASO.md):
  .\demo.ps1 red-verificar                Revisa que ESTA computadora este lista (red.env, Tailscale, firewall...)
  .\demo.ps1 red-ip                       Muestra la IP de esta computadora (para red.env)
  .\demo.ps1 red-firewall                 (Como administrador, una vez) Abre los puertos 5431-5436
  .\demo.ps1 red-nodo <nodo> [nodo...]    Enciende SOLO los nodos que corren en esta computadora
  .\demo.ps1 red-configurar               (Solo en la PC de La Paz) Conecta y configura los 6 nodos

  Nodos: lapaz, santacruz, cochabamba, tarija, oruro, beni
#>
param(
    [Parameter(Position = 0)][string]$Comando = "ayuda",
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Args2
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Set-Location $PSScriptRoot

# Docker Desktop instalado "por usuario" puede no estar en el PATH
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    $env:Path += ";$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;C:\Program Files\Docker\Docker\resources\bin"
}

# Aviso claro si Docker Desktop esta cerrado
if ($Comando -notin @("ayuda", "help") -and -not $env:DEMO_DOCKER_OK) {
    docker info *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Docker Desktop no esta encendido. Abrelo, espera a que diga 'Engine running' y vuelve a intentar." -ForegroundColor Red
        exit 1
    }
    $env:DEMO_DOCKER_OK = "1"   # evita repetir la verificacion en las llamadas internas
}

$NODOS = [ordered]@{
    lapaz      = "nodo1_lapaz"
    santacruz  = "nodo2_santacruz"
    cochabamba = "nodo3_cochabamba"
    tarija     = "nodo4_tarija"
    oruro      = "nodo5_oruro"
    beni       = "nodo6_beni"
}

function Get-Contenedor([string]$n) {
    if (-not $n) { Write-Host "Falta el nombre del nodo: $($NODOS.Keys -join ', ')" -ForegroundColor Red; exit 1 }
    $k = $n.ToLower()
    if ($NODOS.Contains($k)) { return $NODOS[$k] }
    if ($NODOS.Values -contains $k) { return $k }
    Write-Host "Nodo desconocido '$n'. Usa: $($NODOS.Keys -join ', ')" -ForegroundColor Red; exit 1
}

# =====================================================================
#  MODO RED: si existe red.env, los nodos que NO estan en esta computadora
#  se contactan por IP (VPN o WiFi). Puerto de cada nodo: 5430 + numero.
#  Sin red.env todo funciona en una sola PC, como siempre.
# =====================================================================
$NUM = @{ nodo1_lapaz = 1; nodo2_santacruz = 2; nodo3_cochabamba = 3; nodo4_tarija = 4; nodo5_oruro = 5; nodo6_beni = 6 }
$NOMBRE = @{ 1 = "Nodo 1 - La Paz"; 2 = "Nodo 2 - Santa Cruz"; 3 = "Nodo 3 - Cochabamba"
             4 = "Nodo 4 - Tarija"; 5 = "Nodo 5 - Oruro"; 6 = "Nodo 6 - Beni" }
$CLAVE_PG = "bolivia123"
$RED = @{}
$RESPONSABLE = @{}   # nombre del integrante de cada nodo (comentario "| Nombre" en red.env)
$ARCHIVO_RED = Join-Path $PSScriptRoot "red.env"
if (Test-Path $ARCHIVO_RED) {
    foreach ($l in Get-Content $ARCHIVO_RED -Encoding UTF8) {
        if ($l -match '^\s*NODO(\d)_HOST\s*=\s*([^\s#]+)') {
            $nn = [int]$Matches[1]; $RED[$nn] = $Matches[2]
            if ($l -match '\|\s*([^|]+?)\s*$') { $RESPONSABLE[$nn] = ($Matches[1] -replace '\s*\(.*\)$', '') }
        }
    }
}
$script:LOCALES = $null

function Get-LocalesTodos {
    # Todos los contenedores de nodos que existen en ESTA computadora (tambien los de pruebas viejas)
    return @(docker ps -a --format "{{.Names}}" 2>$null | Where-Object { $NUM.ContainsKey($_) })
}

function Get-Locales {
    # Nodos que corren en ESTA computadora (encendidos o apagados)
    if ($null -eq $script:LOCALES) {
        $todos = Get-LocalesTodos
        # DEMO_REMOTOS (solo para probar el modo red en una PC): trata esos nodos como si estuvieran en otra
        $fuera = @(); if ($env:DEMO_REMOTOS) { $fuera = $env:DEMO_REMOTOS -split ',' | ForEach-Object { Get-Contenedor $_.Trim() } }
        # MODO RED: si red.env pone un nodo en OTRA computadora, se ignora el contenedor viejo que haya quedado aqui
        # (por ejemplo una La Paz de una prueba local, que si no se usaria en vez de la central)
        # Solo con la VPN conectada: sin ella esta PC no ve su propia IP de red.env y no hay como decidir
        $mias = @(Get-MisIps) + @("127.0.0.1", "localhost")
        $vpn = @($mias | Where-Object { $_ -like "100.*" -or $_ -like "26.*" }).Count -gt 0
        $ajenos = @()
        if ($vpn) { $ajenos = @($todos | Where-Object { $RED.ContainsKey($NUM[$_]) -and $mias -notcontains $RED[$NUM[$_]] }) }
        $script:LOCALES = @($todos | Where-Object { $fuera -notcontains $_ -and $ajenos -notcontains $_ })
    }
    return $script:LOCALES
}

function Test-Local([string]$c) { return (Get-Locales) -contains $c }

function Get-Direccion([string]$c) {
    # Como se llega a un nodo DESDE los contenedores de esta PC
    if (Test-Local $c) { return @($c, 5432) }
    $n = $NUM[$c]
    if (-not $RED.ContainsKey($n)) {
        Write-Host "El nodo $c no esta en esta computadora y no hay IP para el en red.env (NODO${n}_HOST)." -ForegroundColor Red
        exit 1
    }
    return @($RED[$n], (5430 + $n))
}

function Get-Cliente([switch]$SinEncender) {
    # Contenedor de esta PC conectado a bolivia_red cuyo psql se usa como cliente:
    # un nodo local o, si esta PC no tiene nodos (modo red), el contenedor bolivia_cliente
    $con = @(docker ps --filter "network=bolivia_red" --format "{{.Names}}" 2>$null)
    $nodos = @($con | Where-Object { Test-Local $_ })
    if ($nodos -contains "nodo1_lapaz") { return "nodo1_lapaz" }
    if ($nodos.Count -gt 0) { return $nodos[0] }
    if ($con -contains "bolivia_cliente") { return "bolivia_cliente" }
    if ($SinEncender) { return $null }
    if ($RED.Count -eq 0) {
        Write-Host "No hay ningun nodo encendido en esta computadora. Ejecuta: .\demo.ps1 iniciar" -ForegroundColor Red
        exit 1
    }
    docker compose --progress quiet up -d cliente *> $null
    if ($LASTEXITCODE -ne 0) { Write-Host "No se pudo encender el contenedor cliente." -ForegroundColor Red; exit 1 }
    return "bolivia_cliente"
}

function Get-ConexionRemota([string]$c) {
    $d = Get-Direccion $c
    return "host=$($d[0]) port=$($d[1]) dbname=bolivia user=postgres connect_timeout=3"
}

function Invoke-Sql([string]$contenedor, [string]$consulta, [switch]$Valor) {
    $op = @(); if ($Valor) { $op = @("-tA", "-F", "|") }
    # application_name = usuario@ip: asi el panel web y pg_stat_activity muestran QUIEN esta conectado
    $app = "PGAPPNAME=$(Get-NombreApp)"
    if (Test-Local $contenedor) {
        docker exec -i -e $app $contenedor psql -U postgres -d bolivia @op -c $consulta
    } else {
        docker exec -i -e PGPASSWORD=$CLAVE_PG -e $app (Get-Cliente) psql (Get-ConexionRemota $contenedor) @op -c $consulta
    }
}

function Get-EnvCoordinador {
    # Direccion de cada nodo para el coordinador 2PC (en una PC: valores por defecto)
    $e = @()
    foreach ($c in $NUM.Keys) {
        if ((Test-Local $c) -or -not $RED.ContainsKey($NUM[$c])) { continue }
        $d = Get-Direccion $c
        $e += @("-e", "NODO$($NUM[$c])_HOST=$($d[0])", "-e", "NODO$($NUM[$c])_PORT=$($d[1])")
    }
    return $e
}

function Show-NoLocal([string]$c, [string]$accion) {
    Write-Host "El nodo $c esta en OTRA computadora: no se puede $accion desde aqui." -ForegroundColor Yellow
    Write-Host "Pidele a su companero que ejecute en SU computadora:  .\demo.ps1 $Comando $($Args2[0])" -ForegroundColor Yellow
    Write-Host "(o que desconecte su WiFi / VPN: es una caida de red REAL)." -ForegroundColor Yellow
}

function Write-Titulo([string]$t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }

# =====================================================================
#  CONTROL DE ACCESO: solo entran los trabajadores registrados en la
#  tabla "trabajadores" del nodo central (La Paz). Cada intento, permitido
#  o denegado, queda en la tabla "accesos" (auditoria).
#  La sesion se guarda en el archivo .sesion (no se sube a GitHub) y dura 8 horas.
# =====================================================================
$ARCHIVO_SESION = Join-Path $PSScriptRoot ".sesion"
$script:SESION = $null

function Get-MisIps {
    return @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
        Select-Object -ExpandProperty IPAddress)
}

function Get-IpPrincipal {
    # Prefiere la IP de la VPN (Tailscale 100.x / Radmin 26.x)
    $ips = Get-MisIps
    $vpn = $ips | Where-Object { $_ -like "100.*" -or $_ -like "26.*" } | Select-Object -First 1
    if ($vpn) { return $vpn }
    # Luego la tarjeta real (WiFi / cable), no las virtuales de Docker/WSL (vEthernet)
    $real = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" -and $_.InterfaceAlias -notmatch "vEthernet|Loopback" } |
        Select-Object -First 1 -ExpandProperty IPAddress
    if ($real) { return $real }
    if ($ips.Count -gt 0) { return $ips[0] }
    return "local"
}

function Get-Sesion {
    if ($script:SESION) { return $script:SESION }
    if (-not (Test-Path $ARCHIVO_SESION)) { return $null }
    try { $s = Get-Content $ARCHIVO_SESION -Raw | ConvertFrom-Json } catch { return $null }
    if ([datetime]$s.vence -lt (Get-Date)) { Remove-Item $ARCHIVO_SESION -Force; return $null }
    $script:SESION = $s
    return $s
}

function Get-NombreApp {
    $s = Get-Sesion
    if ($s) { return "$($s.usuario)@$($s.ip)" }
    return "demo.ps1"
}

function ConvertTo-Literal([string]$t) { return "'" + $t.Replace("'", "''") + "'" }

function Test-CentralAlcanzable {
    return (Test-Local "nodo1_lapaz") -or $RED.ContainsKey(1)
}

function Write-Auditoria([string]$accion, [string]$resultado = "PERMITIDO", [string]$motivo = "") {
    # Deja constancia en La Paz; si La Paz no responde, no detiene el comando
    if (-not (Test-CentralAlcanzable)) { return }
    $s = Get-Sesion
    $u = if ($s) { $s.usuario } else { "(sin sesion)" }
    $m = if ($motivo) { ConvertTo-Literal $motivo } else { "NULL" }
    $q = "SELECT registrar_evento($(ConvertTo-Literal $u), $(ConvertTo-Literal (Get-IpPrincipal)), " +
         "$(ConvertTo-Literal "$env:COMPUTERNAME (PowerShell)"), $(ConvertTo-Literal $accion), '$resultado', $m)"
    Invoke-Sql "nodo1_lapaz" $q -Valor *> $null
}

function Install-Seguridad {
    # Instalaciones anteriores a esta version: crea el registro de trabajadores si falta
    $q = "SELECT to_regprocedure('verificar_acceso(text,text,text[],text,text)') IS NOT NULL"
    if ("$(Invoke-Sql 'nodo1_lapaz' $q -Valor 2>$null)".Trim() -eq "t") { return $true }
    Write-Host "Creando el registro de trabajadores en La Paz (scripts/07_seguridad.sql)..." -ForegroundColor DarkGray
    if (Test-Local "nodo1_lapaz") {
        docker exec nodo1_lapaz psql -U postgres -d bolivia -q -v ON_ERROR_STOP=1 -f /scripts/07_seguridad.sql *> $null
    } else {
        docker exec -e PGPASSWORD=$CLAVE_PG (Get-Cliente) psql (Get-ConexionRemota "nodo1_lapaz") -q -v ON_ERROR_STOP=1 -f /scripts/07_seguridad.sql *> $null
    }
    return ("$(Invoke-Sql 'nodo1_lapaz' $q -Valor 2>$null)".Trim() -eq "t")
}

function Start-Central {
    # Enciende SOLO La Paz (alli esta el registro de trabajadores). Devuelve si ya estaba encendida.
    $antes = (docker inspect -f "{{.State.Running}}" nodo1_lapaz 2>$null) -eq "true"
    if (-not $antes) {
        Write-Host "Encendiendo el nodo central (La Paz), donde esta el registro de trabajadores..." -ForegroundColor DarkGray
        docker compose --progress quiet up -d nodo1_lapaz
        for ($i = 0; $i -lt 120; $i++) {
            if ((docker inspect -f "{{.State.Health.Status}}" nodo1_lapaz 2>$null) -eq "healthy") { break }
            Start-Sleep -Seconds 2
        }
    }
    $script:LOCALES = $null
    return $antes
}

function Start-Panel {
    # Enciende el panel web de ESTA computadora. En MODO RED le pasa la IP de los nodos de las demas.
    # Ademas sirve de "agente": por el, la central enciende o apaga los nodos de esta computadora.
    foreach ($n in 1..6) { Remove-Item "Env:NODO${n}_HOST", "Env:NODO${n}_PORT", "Env:NODO${n}_RESPONSABLE" -ErrorAction SilentlyContinue }
    foreach ($n in $RESPONSABLE.Keys) { Set-Item "Env:NODO${n}_RESPONSABLE" $RESPONSABLE[$n] }
    foreach ($c in $NODOS.Values) {
        $n = $NUM[$c]
        if (-not (Test-Local $c) -and $RED.ContainsKey($n)) {
            Set-Item "Env:NODO${n}_HOST" $RED[$n]; Set-Item "Env:NODO${n}_PORT" (5430 + $n)
        }
    }
    docker compose --progress quiet up -d panel *> $null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-NodoRemoto([string]$c, [string]$accion, [string]$usuario, [string]$clave) {
    # Pide al panel de la computadora duena del nodo que lo encienda o apague (API del panel, puerto 8080).
    # El panel de esa PC vuelve a verificar usuario, clave y rol contra La Paz.
    $url = "http://$($RED[$NUM[$c]]):8080"
    $cuerpo = @{ usuario = $usuario; clave = $clave } | ConvertTo-Json
    try {
        Invoke-RestMethod -Uri "$url/api/login" -Method Post -Body $cuerpo -ContentType "application/json" `
            -SessionVariable web -TimeoutSec 6 | Out-Null
        Invoke-RestMethod -Uri "$url/api/nodo/$c/$accion" -Method Post -WebSession $web -TimeoutSec 30 | Out-Null
        return $null
    } catch {
        $det = $null
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) { try { $det = ($_.ErrorDetails.Message | ConvertFrom-Json).error } catch { } }
        if ($det) { return $det }
        return "no responde $url (esa computadora no esta en la VPN, tiene Docker cerrado o su panel apagado)"
    }
}

function Request-Login([string]$u, [string]$p, [string]$accion) {
    # Verifica usuario, clave y computadora (IP) en La Paz. Si es valido, guarda la sesion.
    if (-not (Test-CentralAlcanzable)) {
        Write-Host "No se puede verificar el acceso: La Paz no esta en esta computadora y no hay NODO1_HOST en red.env." -ForegroundColor Red
        return $false
    }
    if (-not $u) { $u = Read-Host "Usuario" }
    if (-not $p) {
        $sec = Read-Host "Clave" -AsSecureString
        $p = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    }
    if (-not (Install-Seguridad)) {
        Write-Host "No se puede verificar el acceso: el nodo central (La Paz) no responde." -ForegroundColor Red
        return $false
    }
    $ips = @(Get-MisIps | ForEach-Object { ConvertTo-Literal $_ })
    $arr = if ($ips.Count -gt 0) { "ARRAY[$($ips -join ',')]::text[]" } else { "NULL" }
    $q = "SELECT resultado, coalesce(nombre,''), coalesce(rol,''), coalesce(nodo_id::text,''), coalesce(motivo,'') " +
         "FROM verificar_acceso($(ConvertTo-Literal $u), $(ConvertTo-Literal $p), $arr, " +
         "$(ConvertTo-Literal "$env:COMPUTERNAME (PowerShell)"), $(ConvertTo-Literal $accion))"
    $r = Invoke-Sql "nodo1_lapaz" $q -Valor 2>$null | Select-Object -First 1
    if (-not $r) { Write-Host "No se pudo contactar al nodo central (La Paz)." -ForegroundColor Red; return $false }
    $f = "$r".Split('|')
    if ($f[0] -ne "PERMITIDO") {
        Remove-Item $ARCHIVO_SESION -Force -ErrorAction SilentlyContinue   # se cierra cualquier sesion anterior
        $script:SESION = $null
        Write-Host "ACCESO DENEGADO: $($f[4])" -ForegroundColor Red
        Write-Host "Solo entran los trabajadores registrados en el nodo central. El intento quedo registrado." -ForegroundColor Red
        return $false
    }
    $script:CREDENCIAL = @($u, $p)   # solo en memoria: reiniciar la reutiliza para no preguntar dos veces
    $nodo = 0; if ($f[3]) { $nodo = [int]$f[3] }
    $s = [ordered]@{ usuario = $u.ToLower(); nombre = $f[1]; rol = $f[2]; nodo = $nodo
                     ip = (Get-IpPrincipal); vence = (Get-Date).AddHours(8).ToString("o") }
    $s | ConvertTo-Json | Set-Content -Path $ARCHIVO_SESION -Encoding UTF8
    $script:SESION = $null
    $extra = if ($nodo) { " - $($NOMBRE[$nodo])" } else { "" }
    Write-Host "ACCESO PERMITIDO. Bienvenido(a), $($f[1]) (rol $($f[2])$extra)" -ForegroundColor Green
    return $true
}

function Get-MotivoDenegado([string]$cmd) {
    # Devuelve $null si el rol de la sesion puede ejecutar el comando, o el motivo si no puede
    $s = Get-Sesion
    $rol = $s.rol
    if ($rol -eq "ADMIN") { return $null }
    $nodoArg = 0
    if ($cmd -in @("psql", "sql", "cortar", "reconectar", "venta", "mas-ventas")) { $nodoArg = $NUM[(Get-Contenedor $Args2[0])] }
    $propio = ($rol -eq "OPERADOR" -and $nodoArg -eq [int]$s.nodo)
    switch ($cmd) {
        { $_ -in @("estado", "monitor", "stock", "panel") } { return $null }
        { $_ -in @("cortar", "reconectar", "venta", "mas-ventas", "psql") } {
            if ($propio) { return $null }
            return "solo el OPERADOR de ese nodo (o el ADMIN) puede hacerlo"
        }
        "sql" {
            if ($propio) { return $null }
            $q = ($Args2[1..($Args2.Count - 1)] -join " ")
            if ($q -match '^\s*(SELECT|EXPLAIN|WITH|SHOW|TABLE)\b' -and
                $q -notmatch '\b(INSERT|UPDATE|DELETE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|COPY|registrar_venta)\b') { return $null }
            return "en ese nodo solo puede hacer consultas de lectura (SELECT / EXPLAIN)"
        }
        { $_ -in @("traspaso", "caida-traspaso", "recuperar") } {
            if ($rol -eq "COORDINADOR") { return $null }
            return "solo el COORDINADOR o el ADMIN ejecutan transacciones distribuidas (2PC)"
        }
        "catalogo" {
            if ($rol -eq "OPERADOR" -and [int]$s.nodo -eq 1) { return $null }
            return "solo el operador de La Paz (maestro del catalogo) o el ADMIN cambian precios"
        }
        default { return "requiere rol ADMIN" }
    }
}

# ---------- Puerta de entrada: estos comandos exigen sesion y permiso ----------
$cmd = $Comando.ToLower()
$PROTEGIDOS = @("estado", "psql", "sql", "cortar", "reconectar", "venta", "traspaso", "caida-traspaso", "stock",
                "mas-ventas", "recuperar", "catalogo", "presentacion", "monitor", "red-configurar", "panel")
$CRITICOS = @("cortar", "reconectar", "venta", "traspaso", "caida-traspaso", "recuperar", "catalogo",
              "mas-ventas", "red-configurar", "psql", "presentacion")
if ($PROTEGIDOS -contains $cmd) {
    $s = Get-Sesion
    if (-not $s) {
        Write-Host "No hay una sesion abierta. Solo los trabajadores registrados pueden usar el sistema." -ForegroundColor Red
        Write-Host "Inicia sesion con:  .\demo.ps1 login   (o .\demo.ps1 iniciar si el sistema esta apagado)" -ForegroundColor Yellow
        exit 1
    }
    $motivo = Get-MotivoDenegado $cmd
    $accion = ("$cmd $($Args2 -join ' ')").Trim()
    if ($accion.Length -gt 110) { $accion = $accion.Substring(0, 110) }
    if ($motivo) {
        Write-Host "PERMISO DENEGADO para $($s.usuario) (rol $($s.rol)): $motivo" -ForegroundColor Red
        Write-Auditoria $accion "DENEGADO" $motivo
        exit 1
    }
    if ($CRITICOS -contains $cmd) { Write-Auditoria $accion }
}

switch ($cmd) {

    "login" {
        if (-not (Test-Local "nodo1_lapaz") -and -not $RED.ContainsKey(1)) {
            Write-Host "La Paz no esta en esta computadora. Si el sistema esta apagado usa: .\demo.ps1 iniciar" -ForegroundColor Yellow
            exit 1
        }
        if (-not (Request-Login $Args2[0] $Args2[1] "login PowerShell")) { exit 1 }
    }

    "logout" {
        if (Get-Sesion) { Write-Auditoria "logout PowerShell" "INFO" }
        Remove-Item $ARCHIVO_SESION -Force -ErrorAction SilentlyContinue
        Write-Host "Sesion cerrada." -ForegroundColor Green
    }

    "quien" {
        $s = Get-Sesion
        if (-not $s) { Write-Host "No hay sesion abierta (.\demo.ps1 login)." -ForegroundColor Yellow; exit 1 }
        Write-Host "Usuario : $($s.usuario)"
        Write-Host "Nombre  : $($s.nombre)"
        Write-Host "Rol     : $($s.rol)$(if ($s.nodo) { ' - ' + $NOMBRE[[int]$s.nodo] })"
        Write-Host "Equipo  : $env:COMPUTERNAME ($($s.ip))"
        Write-Host "Vence   : $(([datetime]$s.vence).ToString('dd/MM/yyyy HH:mm'))"
    }

    "panel" {
        # En MODO RED el panel contacta por IP a los nodos de otras computadoras
        if (-not (Start-Panel)) { Write-Host "No se pudo encender el panel." -ForegroundColor Red; exit 1 }
        Write-Host "Panel web en http://localhost:8080  (entra con tu usuario y clave de trabajador)" -ForegroundColor Green
        Write-Host "Desde otra computadora de la VPN: http://$(Get-IpPrincipal):8080" -ForegroundColor DarkGray
        Start-Sleep -Seconds 2
        Start-Process "http://localhost:8080"
    }

    "iniciar" {
        # 1) Se enciende SOLO La Paz y se identifica al trabajador; si no esta registrado, no entra.
        Write-Titulo "Identificacion del trabajador"
        $estaba = Start-Central
        if (-not (Request-Login $Args2[0] $Args2[1] "iniciar sistema")) {
            if (-not $estaba) { docker compose --progress quiet stop nodo1_lapaz *> $null }
            Write-Host "El sistema NO se inicio." -ForegroundColor Red
            exit 1
        }
        # 2) Trabajador valido: se encienden los demas nodos y se configura todo
        Write-Titulo "Encendiendo los 6 nodos (la primera vez tarda unos minutos)"
        docker rm -f configurador *> $null    # borra el registro de ejecuciones anteriores
        docker compose up -d
        Write-Titulo "Esperando al configurador (replicacion, datos, vistas)..."
        docker wait configurador | Out-Null
        docker logs configurador
        Write-Host "`nPanel web de monitoreo: http://localhost:8080  (o .\demo.ps1 panel)" -ForegroundColor Green
    }

    { $_ -in @("encender", "apagar") } {
        # La central (ADMIN) enciende o apaga cualquier nodo, tambien los de otras computadoras.
        # Un OPERADOR solo puede con el nodo del que es responsable.
        if ($Args2.Count -lt 1) {
            Write-Host "Uso: .\demo.ps1 $cmd <nodo> [nodo...]   o   .\demo.ps1 $cmd todos" -ForegroundColor Yellow; exit 1
        }
        $conts = if ($Args2[0].ToLower() -eq "todos") { @($NODOS.Values) } else { @($Args2 | ForEach-Object { Get-Contenedor $_ }) }
        $texto = ("$cmd $($Args2 -join ' ')").Trim()
        # 1) Identificacion (La Paz guarda el registro de trabajadores)
        if (-not (Get-Sesion)) {
            Write-Titulo "Identificacion del trabajador"
            if (Test-Local "nodo1_lapaz") { Start-Central | Out-Null }
            if (-not (Request-Login $env:DEMO_USUARIO $env:DEMO_CLAVE "login para: $texto")) { exit 1 }
        }
        $s = Get-Sesion
        # 2) Permisos (el rol se vuelve a leer de La Paz: la sesion guardada puede ser de antes de un cambio de rol)
        $q = "SELECT rol || '|' || COALESCE(nodo_id::text,'') FROM trabajadores WHERE usuario = $(ConvertTo-Literal $s.usuario)"
        $act = "$(Invoke-Sql 'nodo1_lapaz' $q -Valor 2>$null)".Trim()
        if ($act -match '^([A-Z]+)\|(\d*)$') {
            $s.rol = $Matches[1]; $s.nodo = if ($Matches[2]) { [int]$Matches[2] } else { $null }
            $s | ConvertTo-Json | Set-Content -Path $ARCHIVO_SESION -Encoding UTF8
        }
        $ajenos = @($conts | Where-Object { $s.rol -ne "ADMIN" -and -not ($s.rol -eq "OPERADOR" -and $NUM[$_] -eq [int]$s.nodo) })
        if ($ajenos.Count -gt 0) {
            $propio = if ($s.rol -eq "OPERADOR") { " Solo puede con su nodo: $($NOMBRE[[int]$s.nodo])." } else { "" }
            Write-Host "PERMISO DENEGADO: $($s.usuario) (rol $($s.rol)) no puede $cmd $($ajenos -join ', ').$propio" -ForegroundColor Red
            Write-Host "Solo la central (ADMIN) enciende y apaga todos los nodos." -ForegroundColor Yellow
            Write-Auditoria $texto "DENEGADO" "solo el ADMIN o el operador de ese nodo"
            exit 1
        }
        if ($cmd -eq "apagar") { Write-Auditoria $texto }   # antes de que La Paz se apague
        # 3) Orden: al encender, La Paz primero (verifica a los trabajadores); al apagar, La Paz al final
        $lp = @($conts | Where-Object { $_ -eq "nodo1_lapaz" }); $otros = @($conts | Where-Object { $_ -ne "nodo1_lapaz" })
        $conts = if ($cmd -eq "encender") { $lp + $otros } else { $otros + $lp }
        $verbo = if ($cmd -eq "encender") { "ENCENDIDO" } else { "APAGADO" }
        Write-Titulo "$(if ($cmd -eq 'encender') { 'Encendiendo' } else { 'Apagando' }): $($conts -join ', ')"
        $clave = $null
        $ok = 0
        $misIps = Get-MisIps
        $localNuevo = $false
        foreach ($c in $conts) {
            $n = $NUM[$c]
            # Es de esta computadora si su contenedor existe aqui, o si red.env le pone una IP de esta PC
            # (por ejemplo despues de "docker compose down -v", cuando el contenedor ya no existe)
            $esMio = (Test-Local $c) -or ($RED.ContainsKey($n) -and $misIps -contains $RED[$n] -and -not $env:DEMO_REMOTOS)
            if ($esMio -and -not (Test-Local $c)) { $localNuevo = $true }
            if ($esMio) {
                if ($cmd -eq "encender") {
                    docker compose --progress quiet up -d $c *> $null
                    $rc = $LASTEXITCODE
                    for ($i = 0; $i -lt 60; $i++) {
                        if ((docker inspect -f "{{.State.Health.Status}}" $c 2>$null) -eq "healthy") { break }
                        Start-Sleep -Seconds 2
                    }
                } else { docker compose --progress quiet stop $c *> $null; $rc = $LASTEXITCODE }
                if ($rc -eq 0) { $ok++; Write-Host ("  {0,-22} {1,-22} {2}" -f $NOMBRE[$n], "esta computadora", $verbo) -ForegroundColor Green }
                else { Write-Host ("  {0,-22} {1,-22} ERROR de Docker" -f $NOMBRE[$n], "esta computadora") -ForegroundColor Red }
            } elseif ($RED.ContainsKey($n)) {
                # El nodo esta en la laptop de un companero: se le pide a SU panel (se confirma la clave una vez)
                if (-not $clave) {
                    $clave = if ($script:CREDENCIAL) { $script:CREDENCIAL[1] } elseif ($env:DEMO_CLAVE) { $env:DEMO_CLAVE } else {
                        $sec = Read-Host "Confirma la clave de $($s.usuario) para controlar las otras computadoras" -AsSecureString
                        [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)) }
                }
                $err = Invoke-NodoRemoto $c $cmd $s.usuario $clave
                if (-not $err) { $ok++; Write-Host ("  {0,-22} {1,-22} {2} (por la VPN)" -f $NOMBRE[$n], $RED[$n], $verbo) -ForegroundColor Green }
                else { Write-Host ("  {0,-22} {1,-22} NO SE PUDO: {2}" -f $NOMBRE[$n], $RED[$n], $err) -ForegroundColor Red }
            } else {
                Write-Host ("  {0,-22} no esta en esta computadora ni tiene IP en red.env" -f $NOMBRE[$n]) -ForegroundColor Yellow
            }
        }
        if ($cmd -eq "encender") { Write-Auditoria $texto }   # La Paz ya esta encendida
        # En modo red el panel de esta PC debe quedar encendido: por el la central controla este nodo
        if ($cmd -eq "encender" -and $RED.Count -gt 0 -and ($localNuevo -or -not (docker ps -q -f "name=^bolivia_panel$" 2>$null))) {
            if (Start-Panel) { Write-Host "Panel de esta computadora encendido (puerto 8080): la central ya puede encender/apagar tu nodo." -ForegroundColor DarkGray }
        }
        Write-Host ""
        $color = if ($ok -eq $conts.Count) { "Green" } else { "Yellow" }
        Write-Host "$ok de $($conts.Count) nodos $($verbo.ToLower()). Miralo en la pagina (.\demo.ps1 panel) o en .\demo.ps1 monitor" -ForegroundColor $color
    }

    "estado" {
        Write-Titulo "Contenedores"
        docker ps -a --filter "name=nodo" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
        foreach ($c in $NODOS.Values) {
            if (-not (Test-Local $c)) {
                if ($RED.ContainsKey($NUM[$c])) { Write-Host "  $c -> en otra computadora ($((Get-Direccion $c) -join ':'))" -ForegroundColor DarkCyan }
                continue
            }
            $redes = docker inspect -f "{{range `$k, `$v := .NetworkSettings.Networks}}{{`$k}} {{end}}" $c 2>$null
            if ($redes -notmatch "bolivia_red") { Write-Host "  $c -> RED CORTADA (aislado)" -ForegroundColor Yellow }
        }
        Write-Titulo "Ventas por nodo (consulta tolerante a fallos desde La Paz)"
        Invoke-Sql "nodo1_lapaz" "SELECT * FROM resumen_ventas_por_nodo();"
    }

    "psql" {
        $c = Get-Contenedor $Args2[0]
        $app = "PGAPPNAME=$(Get-NombreApp)"
        if (Test-Local $c) { docker exec -it -e $app $c psql -U postgres -d bolivia }
        else { docker exec -it -e PGPASSWORD=$CLAVE_PG -e $app (Get-Cliente) psql (Get-ConexionRemota $c) }
    }

    "sql" {
        $c = Get-Contenedor $Args2[0]
        $q = ($Args2[1..($Args2.Count - 1)] -join " ")
        Write-Host "[$c] SQL> $q" -ForegroundColor DarkGray
        Invoke-Sql $c $q
        if ($LASTEXITCODE -ne 0) {
            # La consulta fallo: se revisa si es porque el servidor de ese nodo esta caido
            $n = $NUM[$c]
            if (Test-Local $c) {
                $vivo = (docker inspect -f "{{.State.Running}}" $c 2>$null) -eq "true"
                $donde = "esta computadora"
            } else {
                $d = Get-Direccion $c; $donde = "$($d[0]):$($d[1])"
                $tcp = New-Object Net.Sockets.TcpClient
                try { $vivo = $tcp.ConnectAsync($d[0], [int]$d[1]).Wait(3000) -and $tcp.Connected } catch { $vivo = $false } finally { $tcp.Close() }
            }
            if (-not $vivo) {
                Write-Host ""
                Write-Host "  ************************************************************" -ForegroundColor Red
                Write-Host "   SERVIDOR CAIDO: $($NOMBRE[$n]) no responde ($donde)" -ForegroundColor Red
                Write-Host "   El servidor esta apagado o sin conexion a la red." -ForegroundColor Red
                Write-Host "   Sus datos no estan disponibles hasta que vuelva." -ForegroundColor Red
                Write-Host "  ************************************************************" -ForegroundColor Red
                Write-Auditoria ("consulta a nodo caido: " + $Args2[0]) "INFO" "servidor no responde"
            }
            exit 1
        }
    }

    "cortar" {
        $c = Get-Contenedor $Args2[0]
        if (-not (Test-Local $c)) { Show-NoLocal $c "cortar su red"; exit 1 }
        docker network disconnect bolivia_red $c
        Write-Host "Red cortada: $c esta aislado del resto del pais (sigue encendido)." -ForegroundColor Yellow
    }

    "reconectar" {
        $c = Get-Contenedor $Args2[0]
        if (-not (Test-Local $c)) { Show-NoLocal $c "reconectar su red"; exit 1 }
        docker network connect bolivia_red $c
        Write-Host "Red restaurada: $c vuelve a estar en linea." -ForegroundColor Green
    }

    "venta" {
        $c = Get-Contenedor $Args2[0]
        Write-Titulo "Venta LOCAL en $c (usa solo datos del propio nodo)"
        Invoke-Sql $c @"
SELECT registrar_venta(
         (SELECT id_cliente FROM clientes_datos_generales ORDER BY random() LIMIT 1),
         (1 + floor(random()*200))::int, 1) AS id_venta_nueva;
SELECT count(*) AS ventas_en_este_nodo, max(fecha_hora) AS ultima_venta FROM ventas;
"@
    }

    "traspaso" {
        if ($Args2.Count -lt 4) { Write-Host "Uso: .\demo.ps1 traspaso SC BE 10 5 [pausa_segundos] [pausa_entre_fases]"; exit 1 }
        $extra = @()
        if ($Args2.Count -ge 5 -and [int]$Args2[4] -gt 0) { $extra += @("--pausa", $Args2[4]) }
        # Pausa entre la fase 1 (PREPARE) y la fase 2 (COMMIT): para la prueba de recuperacion
        if ($Args2.Count -ge 6 -and [int]$Args2[5] -gt 0) { $extra += @("--pausa-commit", $Args2[5]) }
        $ce = Get-EnvCoordinador
        docker compose --progress quiet run --rm @ce coordinador traspaso --origen $Args2[0] --destino $Args2[1] `
            --producto $Args2[2] --cantidad $Args2[3] @extra
    }

    "caida-traspaso" {
        Write-Titulo "DEMO: Beni pierde la conexion a mitad del traspaso Santa Cruz -> Beni"
        $ce = Get-EnvCoordinador
        if (-not (Test-Local "nodo6_beni")) {
            # MODO RED: Beni esta en otra computadora; su companero corta la red de verdad
            Write-Host "Beni esta en OTRA computadora. Cuando aparezca la PAUSA DE DEMOSTRACION," -ForegroundColor Yellow
            Write-Host "su companero debe desconectar su WiFi o VPN (o ejecutar .\demo.ps1 cortar beni en su PC)." -ForegroundColor Yellow
            docker compose --progress quiet run --rm @ce coordinador traspaso --origen SC --destino BE --producto 10 --cantidad 25 --pausa 20
            Write-Titulo "Comprobacion en Santa Cruz: el stock NO cambio (rollback automatico)"
            Invoke-Sql "nodo2_santacruz" "SELECT a.departamento_id, i.id_producto, i.stock_actual FROM inventario i JOIN almacenes a USING (id_almacen) WHERE i.id_producto = 10; SELECT gid, prepared FROM pg_prepared_xacts;"
            Write-Titulo "Bitacora del coordinador (La Paz)"
            Invoke-Sql "nodo1_lapaz" "SELECT gid, origen, destino, cantidad, estado, detalle FROM coordinador_2pc_log ORDER BY creado DESC LIMIT 3;"
            Write-Host "Ahora Beni puede volver a conectarse." -ForegroundColor Green
            exit 0
        }
        docker compose --progress quiet run --rm @ce coordinador stock --producto 10
        $job = Start-Job -ScriptBlock {
            param($dir, $path, $ce)
            Set-Location $dir; $env:Path = $path; [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
            docker compose --progress quiet run --rm -T @ce coordinador traspaso --origen SC --destino BE --producto 10 --cantidad 25 --pausa 12 2>&1
        } -ArgumentList $PSScriptRoot, $env:Path, $ce
        Write-Host "Coordinador iniciado; en 8 segundos se cortara la red de Beni..." -ForegroundColor Yellow
        Start-Sleep -Seconds 8
        docker network disconnect bolivia_red nodo6_beni
        Write-Host ">>> RED DE BENI CORTADA <<<" -ForegroundColor Red
        Receive-Job $job -Wait -AutoRemoveJob
        Write-Titulo "Comprobacion en Santa Cruz: el stock NO cambio (rollback automatico)"
        Invoke-Sql "nodo2_santacruz" "SELECT a.departamento_id, i.id_producto, i.stock_actual FROM inventario i JOIN almacenes a USING (id_almacen) WHERE i.id_producto = 10; SELECT gid, prepared FROM pg_prepared_xacts;"
        Write-Titulo "Bitacora del coordinador (La Paz)"
        Invoke-Sql "nodo1_lapaz" "SELECT gid, origen, destino, cantidad, estado, detalle FROM coordinador_2pc_log ORDER BY creado DESC LIMIT 3;"
        docker network connect bolivia_red nodo6_beni
        Write-Host "Red de Beni restaurada." -ForegroundColor Green
    }

    "stock" {
        $ce = Get-EnvCoordinador
        docker compose --progress quiet run --rm @ce coordinador stock --producto $Args2[0]
    }

    "mas-ventas" {
        if ($Args2.Count -lt 2) { Write-Host "Uso: .\demo.ps1 mas-ventas <nodo> <cantidad>   (ej: .\demo.ps1 mas-ventas santacruz 100000)"; exit 1 }
        $c = Get-Contenedor $Args2[0]
        $n = [int]$Args2[1]
        Write-Titulo "Cargando $n ventas nuevas en $c"
        $t = Measure-Command {
            if (Test-Local $c) {
                docker exec -i $c psql -U postgres -d bolivia -q -v ON_ERROR_STOP=1 -v n=$n -f /scripts/06_mas_ventas.sql | Out-Host
            } else {
                docker exec -i -e PGPASSWORD=$CLAVE_PG (Get-Cliente) psql (Get-ConexionRemota $c) -q -v ON_ERROR_STOP=1 -v n=$n -f /scripts/06_mas_ventas.sql | Out-Host
            }
        }
        Write-Host ("Tiempo de carga: {0:N1} segundos" -f $t.TotalSeconds) -ForegroundColor Green
        Write-Titulo "Total nacional visto desde La Paz"
        Invoke-Sql "nodo1_lapaz" "SELECT count(*) AS total_ventas_nacionales FROM ventas_nacionales;"
    }

    "recuperar" {
        $ce = Get-EnvCoordinador
        docker compose --progress quiet run --rm @ce coordinador recuperar
    }

    "catalogo" {
        if ($Args2.Count -lt 2) { Write-Host "Uso: .\demo.ps1 catalogo <id_producto> <nuevo_precio>"; exit 1 }
        $id = [int]$Args2[0]; $precio = $Args2[1]
        Write-Titulo "Actualizando precio del producto $id a Bs $precio en LA PAZ (maestro)"
        Invoke-Sql "nodo1_lapaz" "UPDATE productos_catalogo SET precio_unitario = $precio WHERE id_producto = $id RETURNING id_producto, nombre, precio_unitario;"
        for ($i = 1; $i -le 3; $i++) {
            Start-Sleep -Seconds 1
            Write-Titulo "Precio en cada nodo (lectura $i, +$i s)"
            foreach ($k in $NODOS.Keys) {
                $c = $NODOS[$k]
                $p = Invoke-Sql $c "SELECT precio_unitario FROM productos_catalogo WHERE id_producto = $id" -Valor 2>$null
                if (-not $p) { $p = "(sin respuesta)" }
                $color = if ($p.Trim() -eq ([decimal]$precio).ToString("0.00", [Globalization.CultureInfo]::InvariantCulture)) { "Green" } else { "Yellow" }
                Write-Host ("  {0,-18} Bs {1}" -f $k, $p.Trim()) -ForegroundColor $color
            }
        }
        Write-Titulo "Estado de la replicacion (desde La Paz)"
        Invoke-Sql "nodo1_lapaz" "SELECT * FROM estado_replicacion;"
    }

    "presentacion" {
        # Modo guiado: cada paso muestra QUE HACE, el COMANDO, lo ejecuta y dice QUE DEBE APARECER.
        # Los numeros de paso coinciden con docs/PASO_A_PASO.md
        $D = $PSCommandPath
        $pasos = @(
            @{ N = "2"; P = "A - INFRAESTRUCTURA"; T = "Ver los 6 servidores"
               Q = "Lista los contenedores de Docker. Cada contenedor es un servidor PostgreSQL independiente: un nodo por region, como el servidor de cada sucursal."
               C = "docker compose ps"; R = { docker compose ps }
               V = "6 filas (nodo1_lapaz ... nodo6_beni) con estado 'Up (healthy)'." },
            @{ N = "3"; P = "A - INFRAESTRUCTURA"; T = "Ver que todos responden"
               Q = "La Paz se conecta a los 6 nodos y cuenta cuantas ventas guarda cada uno."
               C = ".\demo.ps1 estado"; R = { & $D estado }
               V = "Los 6 nodos EN LINEA. Entre todos suman 50.000 ventas." },
            @{ N = "4"; P = "B - FRAGMENTACION HORIZONTAL"; T = "Santa Cruz solo tiene sus ventas"
               Q = "Entra al servidor de Santa Cruz y cuenta sus ventas agrupadas por departamento."
               C = ".\demo.ps1 sql santacruz `"SELECT departamento_id, count(*) FROM ventas GROUP BY 1;`""
               R = { & $D sql santacruz "SELECT departamento_id, count(*) FROM ventas GROUP BY 1;" }
               V = "Solo aparece SC. Cada nodo guarda solo las filas de su departamento (fragmento FV2)." },
            @{ N = "4b"; P = "B - FRAGMENTACION HORIZONTAL"; T = "Tarija tiene Tarija y Chuquisaca"
               Q = "Lo mismo en el servidor de Tarija, que es el sub-nodo Sur."
               C = ".\demo.ps1 sql tarija `"SELECT departamento_id, count(*) FROM ventas GROUP BY 1;`""
               R = { & $D sql tarija "SELECT departamento_id, count(*) FROM ventas GROUP BY 1;" }
               V = "Aparecen TJ y CH (fragmento FV4)." },
            @{ N = "5"; P = "B - FRAGMENTACION HORIZONTAL"; T = "El sistema no deja romper la fragmentacion"
               Q = "Intenta guardar una venta de LA PAZ ('LP') en el servidor de SANTA CRUZ."
               C = ".\demo.ps1 sql santacruz `"INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);`""
               R = { & $D sql santacruz "INSERT INTO ventas (departamento_id,id_cliente,id_empleado) VALUES ('LP',20000001,1);" }
               V = "ERROR ... chk_fragmento_ventas. ES CORRECTO: la regla CHECK impide guardar datos en el nodo equivocado." },
            @{ N = "6"; P = "B - FRAGMENTACION VERTICAL"; T = "Beni tiene los datos publicos del cliente"
               Q = "Muestra 3 clientes guardados en Beni."
               C = ".\demo.ps1 sql beni `"SELECT * FROM clientes_datos_generales LIMIT 3;`""
               R = { & $D sql beni "SELECT * FROM clientes_datos_generales LIMIT 3;" }
               V = "NIT, nombre, telefono y direccion. NO hay datos de credito (fragmento FC1)." },
            @{ N = "6b"; P = "B - FRAGMENTACION VERTICAL"; T = "Beni NO tiene datos financieros"
               Q = "Busca la tabla de datos de credito en Beni."
               C = ".\demo.ps1 sql beni `"SELECT * FROM clientes_financiero;`""
               R = { & $D sql beni "SELECT * FROM clientes_financiero;" }
               V = "ERROR: relation 'clientes_financiero' does not exist. ES CORRECTO: esos datos estan SOLO en La Paz (fragmento FC2)." },
            @{ N = "6c"; P = "B - FRAGMENTACION VERTICAL"; T = "La Paz reconstruye el cliente completo"
               Q = "Desde La Paz une los datos generales (que vienen de Beni) con los financieros (de La Paz): CLIENTES = FC1 JOIN FC2."
               C = ".\demo.ps1 sql lapaz `"SELECT * FROM clientes_completos WHERE departamento_id='PA' LIMIT 3;`""
               R = { & $D sql lapaz "SELECT * FROM clientes_completos WHERE departamento_id='PA' LIMIT 3;" }
               V = "Clientes de Pando con TODAS las columnas, incluido limite de credito y riesgo." },
            @{ N = "7"; P = "C - REPLICACION"; T = "El catalogo esta copiado en todos los nodos"
               Q = "Cuenta los productos que tiene guardados el servidor de Oruro."
               C = ".\demo.ps1 sql oruro `"SELECT count(*) FROM productos_catalogo;`""
               R = { & $D sql oruro "SELECT count(*) FROM productos_catalogo;" }
               V = "200: Oruro tiene su propia copia completa del catalogo (replicacion total)." },
            @{ N = "8"; P = "C - REPLICACION"; T = "La copia no se puede modificar"
               Q = "Intenta cambiar un precio en la copia de Beni."
               C = ".\demo.ps1 sql beni `"UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;`""
               R = { & $D sql beni "UPDATE productos_catalogo SET precio_unitario = 1 WHERE id_producto = 1;" }
               V = "ERROR: El catalogo es una REPLICA de solo lectura. ES CORRECTO: solo La Paz cambia precios (Copia Primaria + trigger)." },
            @{ N = "9"; P = "C - REPLICACION"; T = "Estado de la replicacion"
               Q = "La Paz muestra a que nodos les envia el catalogo y si estan al dia."
               C = ".\demo.ps1 sql lapaz `"SELECT * FROM estado_replicacion;`""
               R = { & $D sql lapaz "SELECT * FROM estado_replicacion;" }
               V = "5 nodos en 'streaming' con bytes_pendientes = 0 (todos actualizados)." },
            @{ N = "11"; P = "D - TRANSPARENCIA"; T = "La consulta del enunciado"
               Q = "Cuenta las ventas de TODO el pais con una sola consulta, sin saber en que servidor esta cada una."
               C = ".\demo.ps1 sql lapaz `"SELECT count(*) FROM ventas_nacionales;`""
               R = { & $D sql lapaz "SELECT count(*) FROM ventas_nacionales;" }
               V = "50000. Una sola consulta junto los datos de 6 servidores (VENTAS = FV1 U ... U FV6)." },
            @{ N = "11b"; P = "D - TRANSPARENCIA"; T = "Ventas y monto por departamento"
               Q = "Total de ventas y monto en Bs de cada departamento, con datos de los 6 servidores."
               C = ".\demo.ps1 sql lapaz `"SELECT departamento_id, count(*) AS ventas, sum(total_bs) AS total FROM ventas_nacionales GROUP BY 1 ORDER BY 1;`""
               R = { & $D sql lapaz "SELECT departamento_id, count(*) AS ventas, sum(total_bs) AS total FROM ventas_nacionales GROUP BY 1 ORDER BY 1;" }
               V = "9 filas, una por departamento." },
            @{ N = "12"; P = "D - OPTIMIZACION (diapositivas 29-32)"; T = "Solo se consulta el nodo necesario"
               Q = "EXPLAIN no ejecuta la consulta: muestra COMO la resolveria PostgreSQL. Pedimos ventas de Santa Cruz mayores a 3500 Bs."
               C = ".\demo.ps1 sql lapaz `"EXPLAIN (VERBOSE, COSTS OFF) SELECT id_venta, total_bs FROM ventas_nacionales WHERE departamento_id='SC' AND total_bs > 3500;`""
               R = { & $D sql lapaz "EXPLAIN (VERBOSE, COSTS OFF) SELECT id_venta, total_bs FROM ventas_nacionales WHERE departamento_id='SC' AND total_bs > 3500;" }
               V = "Solo 'Foreign Scan on nodo2.ventas' (descarta los otros 5 nodos) y 'Remote SQL: ... WHERE ...' (el filtro se hace DENTRO de Santa Cruz: push-down)." },
            @{ N = "13"; P = "D - CONSULTA DISTRIBUIDA"; T = "JOIN entre dos nodos"
               Q = "Une ventas de TARIJA con datos de credito de LA PAZ: clientes con credito suspendido o bloqueado."
               C = ".\demo.ps1 sql lapaz `"SELECT * FROM ventas_tarija_con_credito WHERE estado_credito <> 'ACTIVO' LIMIT 5;`""
               R = { & $D sql lapaz "SELECT * FROM ventas_tarija_con_credito WHERE estado_credito <> 'ACTIVO' LIMIT 5;" }
               V = "Ventas con id_venta que empieza en 4 (Tarija) junto a su estado_credito (La Paz)." },
            @{ N = "15"; P = "E - CAIDA DE NODO"; T = "Cortar la red de Beni"
               Q = "Desconecta Beni de la red. Sigue ENCENDIDO pero aislado del pais, como si se cortara su internet."
               C = ".\demo.ps1 cortar beni"; R = { & $D cortar beni }
               V = "'Red cortada: nodo6_beni esta aislado...'" },
            @{ N = "16"; P = "E - CAIDA DE NODO"; T = "Estado con Beni caido"
               Q = "La Paz intenta contactar a los 6 nodos."
               C = ".\demo.ps1 estado"; R = { & $D estado }
               V = "Beni SIN CONEXION; los otros 5 siguen EN LINEA." },
            @{ N = "17"; P = "E - AUTONOMIA LOCAL"; T = "Los demas siguen vendiendo"
               Q = "Registra una venta nueva en Santa Cruz: elige cliente y producto, descuenta inventario y guarda la venta."
               C = ".\demo.ps1 venta santacruz"; R = { & $D venta santacruz }
               V = "Un id_venta_nueva y el contador de ventas subio en 1." },
            @{ N = "18"; P = "E - AUTONOMIA LOCAL"; T = "Beni sigue vendiendo, AISLADO"
               Q = "Registra una venta en Beni, que no tiene red. Usa solo sus datos locales."
               C = ".\demo.ps1 venta beni"; R = { & $D venta beni }
               V = "La venta se guarda igual: AUTONOMIA LOCAL." },
            @{ N = "19"; P = "E - TOLERANCIA A FALLOS"; T = "Reporte nacional con un nodo caido"
               Q = "Cuenta las ventas del pais usando solo los nodos que responden."
               C = ".\demo.ps1 sql lapaz `"SELECT count(*) FROM ventas_nacionales_disponibles();`""
               R = { & $D sql lapaz "SELECT count(*) FROM ventas_nacionales_disponibles();" }
               V = "Aviso 'Nodo 6 - Beni no disponible' y el total de los otros 5 nodos. (Beni sigue desconectado para el paso 20.)" },
            @{ N = "20"; P = "F - CONSISTENCIA EVENTUAL"; T = "Cambiar un precio con Beni desconectado"
               Q = "Cambia el precio del producto 10 a Bs 99.90 en La Paz y revisa el precio en los 6 nodos, 3 veces."
               C = ".\demo.ps1 catalogo 10 99.90"; R = { & $D catalogo 10 99.90 }
               V = "5 nodos en VERDE con 99.90; Beni en AMARILLO con el precio viejo, porque esta aislado." },
            @{ N = "21"; P = "F - CONSISTENCIA EVENTUAL"; T = "Reconectar Beni"
               Q = "Devuelve Beni a la red."
               C = ".\demo.ps1 reconectar beni"; R = { & $D reconectar beni }
               V = "'Red restaurada'." },
            @{ N = "22"; P = "F - CONSISTENCIA EVENTUAL"; T = "Beni se pone al dia solo"
               Q = "Espera 10 segundos y consulta el precio del producto 10 en Beni."
               C = ".\demo.ps1 sql beni `"SELECT id_producto, nombre, precio_unitario FROM productos_catalogo WHERE id_producto = 10;`""
               R = { Write-Host "Esperando 10 segundos a que Beni reciba los cambios pendientes..." -ForegroundColor DarkGray; Start-Sleep -Seconds 10
                     & $D sql beni "SELECT id_producto, nombre, precio_unitario FROM productos_catalogo WHERE id_producto = 10;" }
               V = "99.90: Beni recibio automaticamente el cambio que le faltaba. (Si sale 5.00, repite el paso.)" },
            @{ N = "23"; P = "F - CONSISTENCIA EVENTUAL"; T = "Devolver el precio original"
               Q = "Restaura el precio a Bs 5.00 en todo el pais."
               C = ".\demo.ps1 catalogo 10 5.00"; R = { & $D catalogo 10 5.00 }
               V = "Los 6 nodos en verde con 5.00." },
            @{ N = "24"; P = "G - TRANSACCIONES (2PC)"; T = "Stock antes del traspaso"
               Q = "Muestra cuantas unidades del producto 10 hay en el almacen de cada departamento."
               C = ".\demo.ps1 stock 10"; R = { & $D stock 10 }
               V = "9 filas. ANOTA los numeros de SC y BE." },
            @{ N = "25"; P = "G - TRANSACCIONES (2PC)"; T = "Traspaso normal Santa Cruz -> Beni"
               Q = "Mueve 5 unidades del producto 10 de SC a BE con Compromiso en Dos Fases. (origen destino producto cantidad)"
               C = ".\demo.ps1 traspaso SC BE 10 5"; R = { & $D traspaso SC BE 10 5 }
               V = "FASE 1: los dos votan SI. FASE 2: COMMIT PREPARED en los dos. TRASPASO COMPLETADO: SC bajo 5 y BE subio 5." },
            @{ N = "26"; P = "G - TRANSACCIONES (2PC)"; T = "Beni se cae a mitad del traspaso (PRUEBA CLAVE)"
               Q = "Empieza un traspaso de 25 unidades SC -> BE y, a mitad del proceso, CORTA la red de Beni. Al final reconecta Beni."
               C = ".\demo.ps1 caida-traspaso"; R = { & $D caida-traspaso }
               V = "Santa Cruz vota SI, Beni no responde [X], 'ROLLBACK PREPARED ejecutado en Nodo 2 - Santa Cruz' y TRASPASO ABORTADO: el stock de SC no cambio." },
            @{ N = "27"; P = "H - CONCURRENCIA"; T = "Stock antes de la prueba de concurrencia"
               Q = "Stock del producto 30 en cada departamento."
               C = ".\demo.ps1 stock 30"; R = { & $D stock 30 }
               V = "ANOTA los numeros de SC, BE y CB." },
            @{ N = "27b"; P = "H - CONCURRENCIA"; T = "Dos traspasos del MISMO producto a la vez"
               Q = "Traspaso 1 (SC -> BE, 10 u.) bloquea la fila del producto 30 durante 10 s. Mientras tanto, el traspaso 2 (SC -> CB, 10 u.) intenta sacar el mismo producto."
               C = ".\demo.ps1 traspaso SC BE 30 10 10   +   .\demo.ps1 traspaso SC CB 30 10  (al mismo tiempo)"
               R = {
                   $ce = Get-EnvCoordinador
                   $j = Start-Job -ScriptBlock {
                       param($dir, $path, $ce)
                       Set-Location $dir; $env:Path = $path; [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
                       docker compose --progress quiet run --rm -T @ce coordinador traspaso --origen SC --destino BE --producto 30 --cantidad 10 --pausa 10 2>&1
                   } -ArgumentList $PSScriptRoot, $env:Path, $ce
                   Write-Host ">>> Traspaso 1 (SC -> BE) iniciado: bloquea la fila del producto 30..." -ForegroundColor Yellow
                   Start-Sleep -Seconds 4
                   Write-Host ">>> Traspaso 2 (SC -> CB) del MISMO producto: tiene que ESPERAR" -ForegroundColor Yellow
                   docker compose --progress quiet run --rm @ce coordinador traspaso --origen SC --destino CB --producto 30 --cantidad 10
                   Write-Host "`n>>> Salida del traspaso 1:" -ForegroundColor Yellow
                   Receive-Job $j -Wait -AutoRemoveJob }
               V = "El traspaso 2 espera a que termine el 1 y luego continua. Los dos terminan en COMPLETADO. En el traspaso 2 el stock inicial de SC ya refleja el traspaso 1." },
            @{ N = "28"; P = "H - CONCURRENCIA"; T = "Comprobar que las cuentas cuadran"
               Q = "Stock final del producto 30."
               C = ".\demo.ps1 stock 30"; R = { & $D stock 30 }
               V = "SC bajo exactamente 20 (10 + 10), BE subio 10 y CB subio 10." }
        )
        $desde = if ($Args2.Count -ge 1) { $Args2[0] } else { $null }
        $activo = -not $desde
        foreach ($p in $pasos) {
            if (-not $activo) { if ($p.N -eq $desde) { $activo = $true } else { continue } }
            Clear-Host
            Write-Host "=====================================================================" -ForegroundColor DarkCyan
            Write-Host " PARTE $($p.P)" -ForegroundColor DarkCyan
            Write-Host " PASO $($p.N): $($p.T)" -ForegroundColor Cyan
            Write-Host "=====================================================================" -ForegroundColor DarkCyan
            Write-Host "`nQUE HACE:" -ForegroundColor Yellow
            Write-Host "  $($p.Q)"
            Write-Host "`nCOMANDO:" -ForegroundColor Yellow
            Write-Host "  PS> $($p.C)" -ForegroundColor White
            Write-Host ""
            $r = Read-Host "[Enter] ejecutar   [s] saltar   [q] salir"
            if ($r -eq "q") { break }
            if ($r -eq "s") { continue }
            Write-Host ("-" * 69) -ForegroundColor DarkGray
            & $p.R
            Write-Host ("-" * 69) -ForegroundColor DarkGray
            Write-Host "DEBE APARECER:" -ForegroundColor Green
            Write-Host "  $($p.V)" -ForegroundColor Green
            Read-Host "`n[Enter] siguiente paso" | Out-Null
        }
        Write-Host "`nFin de la presentacion. Para continuar desde un paso: .\demo.ps1 presentacion <numero>" -ForegroundColor Cyan
    }

    "monitor" {
        # Panel en vivo: cada 3 s se conecta a los 6 nodos (en paralelo) y muestra su estado
        $prod = if ($Args2.Count -ge 1) { [int]$Args2[0] } else { 10 }
        $objetivos = @()
        foreach ($c in $NODOS.Values) {
            $n = $NUM[$c]
            if (Test-Local $c) { $objetivos += "$n,$c,5432" }
            elseif ($RED.ContainsKey($n)) { $objetivos += "$n,$($RED[$n]),$(5430 + $n)" }
        }
        $sh = @"
rm -f /tmp/monitor_*
for t in $($objetivos -join ' '); do
  ( IFS=, read n h p <<< "`$t"
    s=`$(date +%s%3N)
    r=`$(psql "host=`$h port=`$p dbname=bolivia user=postgres connect_timeout=2" -tA -F'|' -c "SELECT (SELECT count(*) FROM ventas), coalesce((SELECT precio_unitario::text FROM productos_catalogo WHERE id_producto=$prod),'-')" 2>/dev/null)
    e=`$(date +%s%3N)
    # Si la base no responde: puerto rechazado = la PC esta conectada pero la BD apagada; sin respuesta = PC no conectada
    if [ -n "`$r" ]; then echo "N|`$n|OK|`$r|`$((e-s))"
    else timeout 1.5 bash -c "</dev/tcp/`$h/`$p" 2>/dev/null; rc=`$?
      if [ `$rc -eq 124 ]; then est=SINPC; else est=APAGADA; fi
      echo "N|`$n|`$est|-|-|`$((e-s))"; fi
    if [ "`$n" = "1" ] && [ -n "`$r" ]; then
      psql "host=`$h port=`$p dbname=bolivia user=postgres connect_timeout=2" -tA -F'|' -c "SELECT suscriptor, coalesce(bytes_pendientes,0) FROM estado_replicacion" 2>/dev/null | sed 's/^/R|/'
    fi ) > /tmp/monitor_`${t%%,*} &
done
wait
cat /tmp/monitor_*
"@
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($sh.Replace("`r`n", "`n")))
        $modo = if ($RED.Count -gt 0) { "RED (varias computadoras)" } else { "UNA computadora" }
        if ($RED.Count -gt 0) { Get-Cliente | Out-Null }   # en una PC sin nodos enciende el cliente
        while ($true) {
            $c0 = Get-Cliente -SinEncender
            $filas = @()
            if ($c0) { $filas = @(docker exec -e PGPASSWORD=$CLAVE_PG $c0 bash -c "echo $b64 | base64 -d | bash" 2>$null) }
            $rep = @{}
            foreach ($f in $filas) { if ($f -match '^R\|sub_catalogo_(\w+)\|(\d+)') { $rep[$Matches[1]] = [long]$Matches[2] } }
            Clear-Host
            Write-Host "=====================================================================================" -ForegroundColor DarkCyan
            Write-Host (" MONITOR BoliviaDistribucion   Modo: {0,-26} {1}" -f $modo, (Get-Date -Format "HH:mm:ss")) -ForegroundColor Cyan
            Write-Host "=====================================================================================" -ForegroundColor DarkCyan
            Write-Host (" {0,-20} {1,-22} {2,-16} {3,8} {4,10} {5,8}  {6}" -f "NODO", "UBICACION", "ESTADO", "VENTAS", "PRECIO P$prod", "RESP.", "CATALOGO (replica)")
            Write-Host (" " + ("-" * 98)) -ForegroundColor DarkGray
            $enLinea = 0
            $pcs = 0
            foreach ($c in $NODOS.Values) {
                $n = $NUM[$c]
                $ubic = if (Test-Local $c) { "esta PC" } elseif ($RED.ContainsKey($n)) { "$($RED[$n]):$(5430 + $n)" } else { "(sin IP en red.env)" }
                $f = $filas | Where-Object { $_ -like "N|$n|*" } | Select-Object -First 1
                $p = if ($f) { $f -split '\|' } else { @("N", $n, "SINPC", "-", "-", "-") }
                $ok = $p[2] -eq "OK"
                if ($ok) { $enLinea++ }
                if ($ok -or $p[2] -eq "APAGADA" -or (Test-Local $c)) { $pcs++ }
                $ms = if ($p[5] -ne "-") { "$($p[5]) ms" } else { "-" }
                $repl = if ($n -eq 1) { "maestro (publica)" } elseif (-not $ok) { "DESCONECTADA" } elseif ($rep.ContainsKey("${c}")) { if ($rep[$c] -eq 0) { "al dia" } else { "$($rep[$c]) bytes pendientes" } } else { "DESCONECTADA" }
                Write-Host (" {0,-20} {1,-22} " -f $NOMBRE[$n], $ubic) -NoNewline
                if ($ok) { Write-Host ("{0,-16}" -f "EN LINEA") -ForegroundColor Green -NoNewline }
                elseif (Test-Local $c) { Write-Host ("{0,-16}" -f "CAIDO") -ForegroundColor Red -NoNewline }
                elseif ($p[2] -eq "APAGADA") { Write-Host ("{0,-16}" -f "BD APAGADA") -ForegroundColor Yellow -NoNewline }
                else { Write-Host ("{0,-16}" -f "PC NO CONECTADA") -ForegroundColor Red -NoNewline }
                Write-Host (" {0,8} {1,10} {2,8}  " -f $p[3], $p[4], $ms) -NoNewline
                $colorRep = if ($repl -in @("al dia", "maestro (publica)")) { "Green" } elseif ($repl -eq "DESCONECTADA") { "Red" } else { "Yellow" }
                Write-Host $repl -ForegroundColor $colorRep
            }
            Write-Host (" " + ("-" * 98)) -ForegroundColor DarkGray
            $color = if ($enLinea -eq 6) { "Green" } else { "Yellow" }
            Write-Host (" Computadoras conectadas: {0}/6   Bases de datos en linea: {1}/6" -f $pcs, $enLinea) -ForegroundColor $color
            Write-Host " BD APAGADA = la PC responde pero su nodo no esta encendido.  PC NO CONECTADA = revisar VPN y Docker." -ForegroundColor DarkGray
            if (-not $c0) { Write-Host " No hay ningun nodo conectado en esta computadora para consultar a los demas." -ForegroundColor Red }
            Write-Host " Se actualiza cada 3 segundos. Ctrl+C para salir." -ForegroundColor DarkGray
            Start-Sleep -Seconds 3
        }
    }

    "red-verificar" {
        # Revisa, paso a paso, que ESTA computadora este lista para el modo red y dice como arreglar lo que falte
        Write-Titulo "Verificacion de esta computadora para el MODO RED"
        $script:fallas = 0
        function Show-Chequeo([bool]$bien, [string]$texto, [string]$arreglo) {
            if ($bien) { Write-Host "  [OK]    $texto" -ForegroundColor Green }
            else { $script:fallas++; Write-Host "  [FALTA] $texto" -ForegroundColor Red
                   if ($arreglo) { Write-Host "          -> $arreglo" -ForegroundColor Yellow } }
        }
        Show-Chequeo $true "Docker Desktop encendido" ""
        # 1) red.env
        $hayRed = Test-Path $ARCHIVO_RED
        $raros = @(Get-ChildItem $PSScriptRoot -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(red|nodo).*\.(env|txt)' -and $_.Name -notin @("red.env", "red.env.ejemplo") } | ForEach-Object { $_.Name })
        $arr = "Crea red.env en esta carpeta (ver docs/DEFENSA_POR_INTEGRANTE.md, 'Crear red.env')"
        if ($raros.Count -gt 0) { $arr += ". Tienes '$($raros -join "', '")': el nombre debe ser EXACTAMENTE red.env" }
        Show-Chequeo $hayRed "Archivo red.env en la carpeta del proyecto" $arr
        Show-Chequeo ($RED.ContainsKey(1)) "red.env tiene la IP de La Paz (NODO1_HOST)" "Usa el red.env del grupo (el de Sergio), no el de ejemplo"
        # 2) Tailscale
        $tsExe = "C:\Program Files\Tailscale\tailscale.exe"
        $tsIp = $null
        if (Test-Path $tsExe) { $tsIp = (& $tsExe ip -4 2>$null | Select-Object -First 1) }
        Show-Chequeo ([bool]$tsIp) "Tailscale conectado (IP $tsIp)" "Abre Tailscale y unete a la red del grupo con la llave (tailscale up --auth-key=...)"
        # 3) Que nodos le tocan a esta computadora segun red.env
        $mias = @(Get-MisIps)
        $misNodos = @($RED.Keys | Where-Object { $mias -contains $RED[$_] } | Sort-Object)
        if ($misNodos.Count -gt 0) { Write-Host "  [INFO]  Segun red.env, en esta computadora van: $(($misNodos | ForEach-Object { $NOMBRE[$_] }) -join ', ')" -ForegroundColor Cyan }
        elseif ($hayRed) { Write-Host "  [INFO]  Ningun nodo de red.env tiene la IP de esta computadora (no corre nodos, solo consulta)" -ForegroundColor Cyan }
        # 4) Llegar a La Paz (la central verifica usuario y clave)
        if ($RED.ContainsKey(1) -and $misNodos -notcontains 1) {
            $tcp = Test-NetConnection $RED[1] -Port 5431 -WarningAction SilentlyContinue -InformationLevel Quiet
            Show-Chequeo $tcp "Esta computadora llega a La Paz ($($RED[1]):5431)" "Revisa que Tailscale diga Connected aqui y en la laptop de Sergio, y que Sergio tenga La Paz encendida"
            if ($tcp) {
                $r = docker run --rm postgres:16 pg_isready -h $RED[1] -p 5431 -t 5 2>&1
                Show-Chequeo ($LASTEXITCODE -eq 0) "Docker de esta computadora llega a La Paz" "Reinicia Docker Desktop (clic derecho en la ballena > Restart) y vuelve a verificar"
            }
        }
        # 5) Contenedores de prueba que no le tocan (por ejemplo una La Paz propia)
        $sobran = @(Get-LocalesTodos | Where-Object { $misNodos -notcontains $NUM[$_] })
        Show-Chequeo ($sobran.Count -eq 0) "Sin nodos de prueba que no te tocan" "Tienes $($sobran -join ', ') de una prueba vieja. Borralos (solo esos, no toca tu nodo): docker rm -f $($sobran -join ' ')"
        # 6) Firewall (solo si corre nodos)
        if ($misNodos.Count -gt 0) {
            $fw = [bool](Get-NetFirewallRule -DisplayName "BoliviaDistribucion nodos" -ErrorAction SilentlyContinue)
            Show-Chequeo $fw "Firewall abierto para los nodos" "PowerShell COMO ADMINISTRADOR en esta carpeta: .\demo.ps1 red-firewall"
            # 7) Puertos ocupados por un PostgreSQL instalado en Windows
            $pgWin = @(Get-Service -Name "postgresql*" -ErrorAction SilentlyContinue | Where-Object Status -eq "Running")
            Show-Chequeo ($pgWin.Count -eq 0) "Sin PostgreSQL de Windows ocupando puertos" "Detener el servicio $($pgWin.Name -join ', '): Servicios de Windows > clic derecho > Detener (y Tipo de inicio: Manual)"
            # 8) Sus nodos encendidos
            foreach ($n in $misNodos) {
                $c = $NODOS.Values | Where-Object { $NUM[$_] -eq $n }
                $sano = (docker inspect -f "{{.State.Health.Status}}" $c 2>$null) -eq "healthy"
                Show-Chequeo $sano "$($NOMBRE[$n]) encendido en esta computadora" "Enciendelo: .\demo.ps1 red-nodo $(($NODOS.Keys | Where-Object { $NODOS[$_] -eq $c }))   (la primera vez)  o  .\demo.ps1 encender ..."
            }
        }
        Write-Host ""
        if ($script:fallas -eq 0) { Write-Host "TODO LISTO en esta computadora." -ForegroundColor Green }
        else { Write-Host "Faltan $($script:fallas) cosas: arreglalas en orden (de arriba hacia abajo) y vuelve a ejecutar .\demo.ps1 red-verificar" -ForegroundColor Yellow }
    }

    "red-ip" {
        Write-Titulo "Direcciones IP de esta computadora"
        Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" -and $_.InterfaceAlias -notmatch "vEthernet|Loopback" } |
            ForEach-Object {
                $tipo = if ($_.IPAddress -like "100.*") { "<- Tailscale: usa ESTA en red.env" }
                        elseif ($_.IPAddress -like "26.*") { "<- Radmin VPN: usa ESTA en red.env" }
                        elseif ($_.InterfaceAlias -match "Wi-?Fi") { "<- WiFi (solo si todos estan en la misma red)" } else { "" }
                Write-Host ("  {0,-30} {1,-16} {2}" -f $_.InterfaceAlias, $_.IPAddress, $tipo)
            }
        Write-Host "`nComparte la IP con el grupo: va en red.env como NODOn_HOST de tus nodos." -ForegroundColor Yellow
    }

    "red-firewall" {
        # Abre los puertos 5431-5436 (nodos) y 8080 (panel web) en el firewall de Windows (requiere administrador)
        $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $admin) {
            Write-Host "Abre PowerShell COMO ADMINISTRADOR, entra a la carpeta del proyecto y repite: .\demo.ps1 red-firewall" -ForegroundColor Yellow
            exit 1
        }
        Remove-NetFirewallRule -DisplayName "BoliviaDistribucion nodos" -ErrorAction SilentlyContinue
        New-NetFirewallRule -DisplayName "BoliviaDistribucion nodos" -Direction Inbound -Protocol TCP -LocalPort @("5431-5436", "8080") -Action Allow | Out-Null
        # Permitir el ping: asi la pagina sabe si la computadora esta conectada aunque su nodo este apagado
        Remove-NetFirewallRule -DisplayName "BoliviaDistribucion ping" -ErrorAction SilentlyContinue
        New-NetFirewallRule -DisplayName "BoliviaDistribucion ping" -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Allow | Out-Null
        Write-Host "Firewall listo: las otras computadoras pueden conectarse a los puertos 5431-5436 (nodos) y 8080 (panel web), y hacer ping." -ForegroundColor Green
    }

    "red-nodo" {
        if ($Args2.Count -lt 1) { Write-Host "Uso: .\demo.ps1 red-nodo <nodo> [nodo...]   (ej: .\demo.ps1 red-nodo beni)"; exit 1 }
        $conts = @($Args2 | ForEach-Object { Get-Contenedor $_ })
        # Identificacion: La Paz (registro de trabajadores) debe estar encendida primero
        Write-Titulo "Identificacion del trabajador"
        $estaba = $true
        if ($conts -contains "nodo1_lapaz") { $estaba = Start-Central }
        elseif (-not $RED.ContainsKey(1)) {
            Write-Host "Falta NODO1_HOST en red.env: hace falta La Paz para verificar a los trabajadores." -ForegroundColor Red; exit 1
        }
        if (-not (Request-Login $env:DEMO_USUARIO $env:DEMO_CLAVE "red-nodo $($Args2 -join ' ')")) {
            if (-not $estaba) { docker compose --progress quiet stop nodo1_lapaz *> $null }
            exit 1
        }
        $s = Get-Sesion
        $ajenos = @($conts | Where-Object { $s.rol -ne "ADMIN" -and -not ($s.rol -eq "OPERADOR" -and $NUM[$_] -eq [int]$s.nodo) })
        if ($ajenos.Count -gt 0) {
            Write-Host "PERMISO DENEGADO: $($s.usuario) (rol $($s.rol)) no puede encender $($ajenos -join ', ')." -ForegroundColor Red
            Write-Auditoria "red-nodo $($Args2 -join ' ')" "DENEGADO" "no es el operador de ese nodo"
            if (-not $estaba) { docker compose --progress quiet stop nodo1_lapaz *> $null }
            exit 1
        }
        Write-Titulo "Encendiendo en esta computadora: $($conts -join ', ')"
        docker compose --progress quiet up -d @conts
        Write-Host "Esperando a que esten listos..." -ForegroundColor DarkGray
        foreach ($c in $conts) {
            for ($i = 0; $i -lt 60; $i++) {
                if ((docker inspect -f "{{.State.Health.Status}}" $c 2>$null) -eq "healthy") { break }
                Start-Sleep -Seconds 2
            }
            Write-Host "  $c -> $(docker inspect -f '{{.State.Health.Status}}' $c)" -ForegroundColor Green
        }
        # El panel de esta PC queda encendido: por el, la central puede encender o apagar este nodo
        if ($RED.Count -gt 0 -and (Start-Panel)) {
            Write-Host "Panel de esta computadora encendido (puerto 8080): la central ya puede encender/apagar tu nodo." -ForegroundColor DarkGray
        }
        & $PSCommandPath red-ip
        Write-Host "Cuando los 6 nodos esten encendidos, la PC de La Paz ejecuta: .\demo.ps1 red-configurar" -ForegroundColor Cyan
    }

    "red-configurar" {
        if (-not (Test-Local "nodo1_lapaz")) { Write-Host "Ejecuta red-configurar en la computadora de LA PAZ." -ForegroundColor Red; exit 1 }
        if (-not $RED.ContainsKey(1)) { Write-Host "Falta NODO1_HOST (la IP de esta PC) en red.env: los demas nodos la usan para recibir el catalogo." -ForegroundColor Red; exit 1 }
        $envs = @()
        foreach ($c in $NODOS.Values) {
            $n = $NUM[$c]; $d = Get-Direccion $c
            $envs += @("-e", "H$n=$($d[0])", "-e", "P$n=$($d[1])")
            # Como llega cada nodo a La Paz (para su suscripcion al catalogo)
            if (Test-Local $c) { $envs += @("-e", "SH$n=nodo1_lapaz", "-e", "SP$n=5432") }
            else { $envs += @("-e", "SH$n=$($RED[1])", "-e", "SP$n=5431") }
        }
        Write-Titulo "Configurando el sistema distribuido en red (replicacion, datos, vistas)"
        docker compose --progress quiet run --rm --no-deps @envs configurador
    }

    "reiniciar" {
        # Borrar todo es la accion mas peligrosa: solo un ADMIN identificado puede hacerlo
        Write-Titulo "Reiniciar BORRA todos los datos: se requiere un usuario ADMIN"
        Start-Central | Out-Null
        if (-not (Request-Login $Args2[0] $Args2[1] "reiniciar (borrar todo)")) { exit 1 }
        if ((Get-Sesion).rol -ne "ADMIN") {
            Write-Host "PERMISO DENEGADO: solo un ADMIN puede borrar y recrear el sistema." -ForegroundColor Red
            Write-Auditoria "reiniciar (borrar todo)" "DENEGADO" "requiere rol ADMIN"
            exit 1
        }
        Write-Host "Esto BORRA todos los datos y recrea el sistema. Continuar? (s/n)" -ForegroundColor Yellow
        if ((Read-Host) -ne "s") { exit 0 }
        Write-Auditoria "reiniciar (borrar todo)"
        docker compose down -v
        Write-Host "Sistema borrado. Al recrearlo, el registro de trabajadores vuelve a los usuarios iniciales." -ForegroundColor Yellow
        & $PSCommandPath iniciar $script:CREDENCIAL[0] $script:CREDENCIAL[1]
    }

    default {
        foreach ($l in (Get-Content $PSCommandPath | Select-Object -Skip 1)) { if ($l -eq "#>") { break }; Write-Host $l }
    }
}
