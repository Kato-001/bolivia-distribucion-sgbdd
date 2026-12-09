<#
  Construye el modelo BoliviaDistribucion.qea en Enterprise Architect y exporta
  los diagramas como PNG (para el informe).

  Requisitos: Enterprise Architect ABIERTO (se conecta a la ventana abierta).
  Uso:  python generar_especificacion.py ;  .\generar_diagramas_ea.ps1
#>
$ErrorActionPreference = "Stop"
$aqui = $PSScriptRoot
$spec = Get-Content (Join-Path $aqui "especificacion.json") -Raw -Encoding UTF8 | ConvertFrom-Json

$app = [Runtime.InteropServices.Marshal]::GetActiveObject("EA.App")
$r = $app.Repository
$proy = $r.GetProjectInterface()

# ---------- Modelo nuevo a partir de la base vacia de EA ----------
$qea = Join-Path $aqui "BoliviaDistribucion.qea"
$r.CloseFile()
if (Test-Path $qea) { Remove-Item $qea -Force }
$eaDir = Split-Path (Get-Process EA | Select-Object -First 1).Path
Copy-Item (Join-Path $eaDir "EABase.qea") $qea
if (-not $r.OpenFile($qea)) { throw "No se pudo abrir $qea" }
for ($i = $r.Models.Count - 1; $i -ge 0; $i--) { $r.Models.DeleteAt($i, $false) }
$r.Models.Refresh()
$raiz = $r.Models.AddNew("BoliviaDistribucion S.A. - SGBDD", "Package"); $raiz.Update() | Out-Null

function Texto([string]$t) { return ($t -replace "`r?`n", "`r`n") }

function Add-Objeto($dia, $el, [int]$x, [int]$y, [int]$w, [int]$h) {
    $o = $dia.DiagramObjects.AddNew("l=$x;r=$($x + $w);t=$y;b=$($y + $h);", "")
    $o.ElementID = $el.ElementID
    $o.Update() | Out-Null
    return $o
}

function Add-Nota($pkg, $dia, [string]$texto, [int]$x, [int]$y, [int]$w, [int]$h) {
    $n = $pkg.Elements.AddNew("", "Note"); $n.Notes = (Texto $texto); $n.Update() | Out-Null
    Add-Objeto $dia $n $x $y $w $h | Out-Null
    return $n
}

function Add-Conector($de, $a, [string]$tipo, [string]$nombre, [string]$estereotipo) {
    $c = $de.Connectors.AddNew($nombre, $tipo)
    $c.SupplierID = $a.ElementID
    if ($estereotipo) { $c.Stereotype = $estereotipo }
    $c.Update() | Out-Null
    return $c
}

$imagenes = @()
foreach ($p in $spec.paquetes) {
    Write-Host "Paquete: $($p.nombre)"
    $pkg = $raiz.Packages.AddNew($p.nombre, "Package"); $pkg.Update() | Out-Null
    $tipoDia = if ($p.tipo -eq "despliegue") { "Deployment" } else { "Logical" }
    $dia = $pkg.Diagrams.AddNew($p.diagrama, $tipoDia); $dia.Update() | Out-Null
    $els = @{}

    if ($p.tipo -eq "tablas") {
        $x = 0
        foreach ($t in $p.tablas) {
            $el = $pkg.Elements.AddNew($t.nombre, "Class")
            $el.Stereotype = "table"; $el.Gentype = "PostgreSQL"
            if ($t.nota) { $el.Notes = $t.nota }
            $el.Update() | Out-Null
            $i = 0; $ancho = $t.nombre.Length
            foreach ($c in $t.cols) {
                $a = $el.Attributes.AddNew($c.nombre, $c.tipo)
                $a.Stereotype = "column"; $a.Pos = $i; $i++
                $a.AllowDuplicates = [bool]$c.nn          # en EA: NOT NULL
                if ($c.largo) { $a.Length = $c.largo }
                if ($c.prec) { $a.Precision = $c.prec; $a.Scale = $c.esc }
                $a.Update() | Out-Null
                $ancho = [Math]::Max($ancho, $c.nombre.Length + $c.tipo.Length + 8)
            }
            $pks = @($t.cols | Where-Object { $_.pk })
            if ($pks.Count -gt 0) {
                $m = $el.Methods.AddNew("PK_$($t.nombre)", ""); $m.Stereotype = "PK"; $m.Update() | Out-Null
                foreach ($c in $pks) { $q = $m.Parameters.AddNew($c.nombre, $c.tipo); $q.Update() | Out-Null }
            }
            $el.Attributes.Refresh(); $el.Methods.Refresh()
            $els[$t.nombre] = $el
            $els["_cols_" + $t.nombre] = $t.cols.Count
            $els["_ancho_" + $t.nombre] = $ancho
        }
        # Claves foraneas
        foreach ($f in $p.fks) {
            $de = $els[$f.de]; $a = $els[$f.a]
            if ($f.logica) { $c = Add-Conector $de $a "Association" "registra" "" }
            else {
                $c = Add-Conector $de $a "Association" "" "FK"
                $m = $de.Methods.AddNew("FK_$($f.de)_$($f.a)", ""); $m.Stereotype = "FK"; $m.Update() | Out-Null
                foreach ($col in $f.cols) { $q = $m.Parameters.AddNew($col, ""); $q.Update() | Out-Null }
                $els["_fks_" + $f.de] = 1 + [int]$els["_fks_" + $f.de]
            }
            $c.ClientEnd.Cardinality = if ($f.uno_a_uno) { "0..1" } else { "0..*" }
            $c.SupplierEnd.Cardinality = "1"
            $c.Update() | Out-Null
        }
        # Funciones (procedimientos almacenados)
        foreach ($fn in $p.funciones) {
            $el = $pkg.Elements.AddNew($fn.nombre, "Class")
            $el.Stereotype = "function"; $el.Gentype = "PostgreSQL"; $el.Notes = $fn.nota; $el.Update() | Out-Null
            $m = $el.Methods.AddNew($fn.nombre, $fn.retorno); $m.Notes = $fn.firma; $m.Update() | Out-Null
            foreach ($par in ($fn.firma.Trim("()") -split ",\s*")) {
                $tp = "text"; $nm = $par
                if ($par -match "^(\S+)\s+(.+)$") { $nm = $Matches[1]; $tp = $Matches[2] }
                $q = $m.Parameters.AddNew($nm, $tp); $q.Update() | Out-Null
            }
            $els[$fn.nombre] = $el; $els["_cols_" + $fn.nombre] = 0; $els["_ancho_" + $fn.nombre] = 34
            foreach ($u in $fn.usa) { Add-Conector $el $els[$u] "Dependency" "usa" "" | Out-Null }
        }
        # Colocar cada tabla con un tamano acorde a sus columnas
        foreach ($k in @($els.Keys | Where-Object { $_ -notlike "_*" })) {
            $n = [int]$els["_cols_$k"] + 1 + [int]$els["_fks_$k"] + 1
            $w = [Math]::Max(170, 9 * [int]$els["_ancho_$k"])
            Add-Objeto $dia $els[$k] $x 0 $w (40 + 15 * $n) | Out-Null
            $x += $w + 40
        }
        $dia.DiagramObjects.Refresh()
        $proy.LayoutDiagramEx($dia.DiagramGUID, 0, 4, 30, 30, $true) | Out-Null
        $dia = $r.GetDiagramByID($dia.DiagramID)
        # Las tablas sin relaciones (EA las pone en una sola fila) se acomodan en una cuadricula
        $conectadas = @{}
        foreach ($f in $p.fks) { $conectadas[$els[$f.de].ElementID] = 1; $conectadas[$els[$f.a].ElementID] = 1 }
        foreach ($fn in $p.funciones) { $conectadas[$els[$fn.nombre].ElementID] = 1 }
        $sueltas = @(); $maxR = 0
        foreach ($o in $dia.DiagramObjects) {
            if ($conectadas.ContainsKey($o.ElementID)) { $maxR = [Math]::Max($maxR, $o.right) } else { $sueltas += $o }
        }
        if ($conectadas.Count -gt 0 -and $sueltas.Count -gt 0) {
            $x0 = $maxR + 60; $y = 20; $col = 0; $altoFila = 0; $xs = $x0
            foreach ($o in $sueltas) {
                $w = $o.right - $o.left; $h = [Math]::Abs($o.top - $o.bottom)
                $o.left = $xs; $o.right = $xs + $w; $o.top = -$y; $o.bottom = -($y + $h); $o.Update() | Out-Null
                $altoFila = [Math]::Max($altoFila, $h); $col++; $xs += $w + 40
                if ($col -eq 2) { $col = 0; $xs = $x0; $y += $altoFila + 40; $altoFila = 0 }
            }
            $dia.DiagramObjects.Refresh()
        }
        # Notas debajo del diagrama
        $maxB = 0
        foreach ($o in $dia.DiagramObjects) { $maxB = [Math]::Max($maxB, [Math]::Abs($o.bottom)) }
        $yn = $maxB + 40
        foreach ($nt in $p.notas) { Add-Nota $pkg $dia $nt 10 $yn 760 110 | Out-Null; $yn += 130 }
    }
    else {
        # ---------- Despliegue: posiciones fijas ----------
        foreach ($n in $p.nodos) {
            $el = $pkg.Elements.AddNew($n.nombre, "Node"); $el.Stereotype = $n.est; $el.Update() | Out-Null
            Add-Objeto $dia $el $n.x $n.y 300 100 | Out-Null
            $nota = Add-Nota $pkg $dia $n.nota $n.nx $n.ny 300 130
            Add-Conector $nota $el "NoteLink" "" "" | Out-Null
            $els[$n.id] = $el
        }
        foreach ($e in $p.enlaces) {
            $tipo = if ($e.dep) { "Dependency" } else { "Association" }
            Add-Conector $els[$e.de] $els[$e.a] $tipo $e.texto "" | Out-Null
        }
        foreach ($nt in $p.notas) { Add-Nota $pkg $dia $nt 40 1260 1780 60 | Out-Null }
    }
    $dia.Update() | Out-Null
    $r.ReloadDiagram($dia.DiagramID)
    $png = Join-Path $aqui $p.imagen
    if (Test-Path $png) { Remove-Item $png -Force }
    $proy.PutDiagramImageToFile($dia.DiagramGUID, $png, 1) | Out-Null
    $imagenes += $png
    Write-Host "   -> $($p.imagen)"
}
$r.RefreshModelView(0)
Write-Host "Modelo: $qea"
$imagenes | ForEach-Object { Write-Host ("  {0}  {1:N0} KB" -f (Split-Path $_ -Leaf), ((Get-Item $_).Length / 1KB)) }
