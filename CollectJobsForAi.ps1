#Requires -Version 5.1
<#
.SYNOPSIS
    Interfaz gráfica (Windows Forms) para recolectar ofertas remotas desde RSS, APIs JSON y JSearch,
    aplicar prefiltros por título y generar un archivo Markdown listo para analizar en un chat de IA.
.NOTES
    Guardar este archivo en UTF-8 con BOM.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[System.Net.ServicePointManager]::Expect100Continue = $false

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ==============================================================================
# FUNCIONES AUXILIARES
# ==============================================================================

function Clean-HtmlText {
    param([string]$Html)
    if ([string]::IsNullOrWhiteSpace($Html)) { return "" }
    $decoded = [System.Net.WebUtility]::HtmlDecode($Html)
    $noTags  = [regex]::Replace($decoded, "<[^>]+>", " ")
    $clean   = [regex]::Replace($noTags, "\s+", " ").Trim()
    return $clean
}

function Get-NestedProperty {
    param(
        $Object,
        [string[]]$PathParts
    )
    $current =$Object
    foreach ($part in $PathParts) {
        if ($null -eq $current) { return $null }
        if ($current -is [System.Collections.IDictionary] -and $current.Contains($part)) {$current = $current[$part]
        }
        elseif ($current.PSObject.Properties[$part]) {$current = $current.$part
        }
        else {
            return $null
        }
    }
    return $current
}

function Get-SafePropValue {
    param(
        $Object,
        [string]$PropName
    )
    if ($null -eq $Object) { return $null }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($PropName)) { return $Object[$PropName] }
        return $null
    }
    if ($Object.PSObject.Properties[$PropName]) {
        return $Object.$PropName
    }
    return $null
}

function Get-JobId {
    param([hashtable]$Job)
    $raw = "{0}|{1}|{2}" -f $Job.source, $Job.title, $Job.link
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($raw)
		$hash  = $sha.ComputeHash($bytes)
        return ([BitConverter]::ToString($hash) -replace "-", "").Substring(0, 16)
    }
    finally {
        $sha.Dispose()
    }
}

function Test-IsRelevantTitle {
    param(
        [string]$Title,
        [string[]]$IncludeKeywords,
        [string[]]$ExcludeKeywords
    )
    if ([string]::IsNullOrWhiteSpace($Title)) { return $false }
    $t =$Title.ToLowerInvariant()

    if ($ExcludeKeywords) {
        foreach ($ex in $ExcludeKeywords) {
            if (-not [string]::IsNullOrWhiteSpace($ex) -and $t.Contains($ex.ToLowerInvariant())) {
                return $false
            }
        }
    }

    if (-not $IncludeKeywords -or $IncludeKeywords.Count -eq 0) { return $true }

    foreach ($inc in $IncludeKeywords) {
        if (-not [string]::IsNullOrWhiteSpace($inc) -and $t.Contains($inc.ToLowerInvariant())) {
            return $true
        }
    }
    return $false
}

function Resolve-ProfileConfigPath {
    param([string]$ProfilePath)

    if (-not [string]::IsNullOrWhiteSpace($ProfilePath)) {
        $baseName = [System.IO.Path]::GetFileNameWithoutExtension($ProfilePath) # ej: perfil_it
        $suffix   = $baseName -replace '^perfil[_-]?', ''                       # ej: it

        $candidates = @(
            (Join-Path $PSScriptRoot "config_${suffix}.psd1"),
            (Join-Path $PSScriptRoot "${baseName}.psd1")
        )
        foreach ($cand in $candidates) {
            if (-not [string]::IsNullOrWhiteSpace($suffix) -and (Test-Path $cand)) {
                return $cand
            }
        }
    }

    return (Join-Path $PSScriptRoot "config.psd1")
}

# ==============================================================================
# LÓGICA PRINCIPAL DE RECOLECCIÓN Y EXPORTACIÓN
# ==============================================================================

function Start-JobCollection {
    param(
        [string]$SelectedProfilePath,
		[string]$SelectedConfigPath = "",
        [string]$Language = "English",
        [bool]$IncludeJSearch =$false,
        [bool]$IgnoreSeenHistory =$false,
        [scriptblock]$OnLog = $null
    )

	$LogMessages = New-Object System.Collections.Generic.List[string]
    $log = {
        param([string]$msg)
        [void]$LogMessages.Add($msg)
        if ($OnLog -is [scriptblock]) {
            & $OnLog $msg
        }
        elseif (Get-Command -Name "Append-GuiLog" -ErrorAction SilentlyContinue) {
            Append-GuiLog $msg
        }
    }
	
	$ConfigPath = if (-not [string]::IsNullOrWhiteSpace($SelectedConfigPath) -and (Test-Path $SelectedConfigPath)) {
        $SelectedConfigPath
    } else {
        Resolve-ProfileConfigPath -ProfilePath $SelectedProfilePath
    }
	& $log ("Config cargada: {0}" -f (Split-Path $ConfigPath -Leaf))
    $Config = Import-PowerShellDataFile -Path $ConfigPath


    $ProfileText = ""
    if (-not [string]::IsNullOrWhiteSpace($SelectedProfilePath) -and (Test-Path $SelectedProfilePath)) {
        $ProfileText = Get-Content -Path $SelectedProfilePath -Raw -Encoding UTF8
    }
    else {
        & $log "ADVERTENCIA: No se seleccionó un perfil válido; se generará el archivo sin perfil incrustado."
    }

    # Cargar historial opcional de ofertas ya vistas
    $SeenPath = Join-Path $PSScriptRoot "seen_jobs.json"
    $SeenIds  = New-Object 'System.Collections.Generic.HashSet[string]'
    if (-not $IgnoreSeenHistory -and (Test-Path $SeenPath)) {
        try {
            $seenArr = Get-Content -Path $SeenPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($id in $seenArr) {
                if (-not [string]::IsNullOrWhiteSpace([string]$id)) {
                    [void]$SeenIds.Add([string]$id)
                }
            }
            & $log ("Historial cargado: {0} ofertas previas ignoradas." -f $SeenIds.Count)
        }
        catch {
            & $log "ADVERTENCIA: No se pudo leer seen_jobs.json; se continuará sin filtrar historial previo."
        }
    }

    $IncludeList = if ($Config.ContainsKey("IncludeKeywords")) { 
						$Config.IncludeKeywords 
				   } elseif ($Config.ContainsKey("Keywords")) {
					   $Config.Keywords 
					 } else { @() }
					 
	$ExcludeList = if ($Config.ContainsKey("ExcludeKeywords")) { $Config.ExcludeKeywords } else { @() }

    $CollectedJobs = @()

    # 1. RSS Feeds (soporta RSS 2.0 y Atom de forma segura bajo StrictMode)
    if ($Config.ContainsKey("RssFeeds") -and $Config.RssFeeds) {$rssIdx = 0
        foreach ($feed in $Config.RssFeeds) {
            $rssIdx++
			$feedName = if ($feed -is [hashtable] -and $feed.ContainsKey("Name")) { $feed.Name } else { "RSS-$rssIdx" }
            $feedUri  = if ($feed -is [hashtable] -and $feed.ContainsKey("Uri"))  { $feed.Uri }  else { [string]$feed }

            & $log ("[RSS] Consultando {0}..." -f $feedName)
            try {
                $resp = Invoke-RestMethod -Uri $feedUri -Method Get -TimeoutSec 25 -Headers @{ "User-Agent" = "Mozilla/5.0 JobCollector/1.0" }
                $items = @()

                $rssNode  = Get-SafePropValue -Object $resp -PropName "rss"
                $feedNode = Get-SafePropValue -Object $resp -PropName "feed"

                if ($rssNode) {
                    $channelNode = Get-SafePropValue -Object $rssNode -PropName "channel"
                    $rawItems    = Get-SafePropValue -Object $channelNode -PropName "item"
                    if ($rawItems) { $items = @($rawItems) }
                }
                elseif ($feedNode) {
                    $rawEntries = Get-SafePropValue -Object $feedNode -PropName "entry"
                    if ($rawEntries) { $items = @($rawEntries) }
                }
                else {
                    & $log ("[RSS] {0}: la respuesta no contiene estructura RSS ni Atom válida (posible bloqueo HTML)." -f $feedName)
                    continue
                }

                $matched = 0
                foreach ($item in $items) {
                    $rawTitle = Get-SafePropValue -Object $item -PropName "title"
                    $title = if ($rawTitle -is [string]) {$rawTitle
                    } elseif (Get-SafePropValue -Object $rawTitle -PropName "#text") {
                        [string](Get-SafePropValue -Object $rawTitle -PropName "#text")
                    } else {
                        [string]$rawTitle
                    }

                    if (-not (Test-IsRelevantTitle -Title $title -IncludeKeywords $IncludeList -ExcludeKeywords$ExcludeList)) { continue }

                    $rawLink = Get-SafePropValue -Object $item -PropName "link"
                    $link = if ($rawLink -is [string]) {$rawLink
                    } elseif (Get-SafePropValue -Object $rawLink -PropName "href") {
                        [string](Get-SafePropValue -Object $rawLink -PropName "href")
                    } elseif ($rawLink -is [System.Array] -and $rawLink.Count -gt 0) {
                        $firstHref = Get-SafePropValue -Object $rawLink[0] -PropName "href"
                        if ($firstHref) { [string]$firstHref } else { [string]$rawLink[0] }
                    } else {
                        ""
                    }

                    $descObj = Get-SafePropValue -Object $item -PropName "description"
                    if (-not $descObj) { $descObj = Get-SafePropValue -Object $item -PropName "summary" }
                    if (-not $descObj) { $descObj = Get-SafePropValue -Object $item -PropName "content" }
                    $descText = if ($descObj -is [string]) {$descObj
                    } elseif (Get-SafePropValue -Object $descObj -PropName "#text") {
                        [string](Get-SafePropValue -Object $descObj -PropName "#text")
                    } else {
                        [string]$descObj
                    }

                    $CollectedJobs += @{
                        source       = $feedName
                        title        = $title.Trim()
                        company_name = "See posting"
                        location     = "Remote"
                        description  = Clean-HtmlText -Html $descText
                        link         = $link.Trim()
                    }
                    $matched++
                }
                & $log ("[RSS] {0}: {1} ofertas coincidentes." -f $feedName,$matched)
            }
            catch {
                & $log ("[RSS] Error en {0}: {1}" -f $feedName,$_.Exception.Message)
            }
        }
    }

    # 2. JSON APIs (Arbeitnow, Jobicy, Himalayas, etc.)
    if ($Config.ContainsKey("JsonApis") -and $Config.JsonApis) {
        foreach ($api in $Config.JsonApis) {
            & $log ("[JSON] Consultando {0}..." -f $api.Name)
            try {
                $resp  = Invoke-RestMethod -Uri $api.Uri -Method Get -TimeoutSec 25 -Headers @{ "User-Agent" = "Mozilla/5.0 JobCollector/1.0" }
                $items = @(Get-NestedProperty -Object $resp -PathParts $api.ItemsPathParts)

                $matched = 0
                foreach ($item in $items) {
                    if ($null -eq $item) { continue }$title = [string](Get-NestedProperty -Object $item -PathParts @($api.TitleProp))
                    if (-not (Test-IsRelevantTitle -Title $title -IncludeKeywords $IncludeList -ExcludeKeywords $ExcludeList)) { continue }

                    $company  = [string](Get-NestedProperty -Object $item -PathParts @($api.CompanyProp))
					$locRaw   = Get-NestedProperty -Object $item -PathParts @($api.LocationProp)
                    $location = if ($locRaw -is [System.Array]) { ($locRaw -join ", ") } else { [string]$locRaw }
                    $desc     = [string](Get-NestedProperty -Object $item -PathParts @($api.DescProp))
					$link     = [string](Get-NestedProperty -Object $item -PathParts @($api.LinkProp))

                    $CollectedJobs += @{
                        source       = $api.Name
                        title        = $title.Trim()
                        company_name = if ([string]::IsNullOrWhiteSpace($company)) { "N/A" } else { $company.Trim() }
                        location     = if ([string]::IsNullOrWhiteSpace($location)) { "Remote" } else { $location.Trim() }
                        description  = Clean-HtmlText -Html $desc
                        link         = $link.Trim()
                    }
                    $matched++
                }
                & $log ("[JSON] {0}: {1} ofertas coincidentes." -f $api.Name, $matched)
            }
            catch {
                & $log ("[JSON] Error en {0}: {1}" -f $api.Name, $_.Exception.Message)
            }
        }
    }

    # 3. RapidAPI JSearch (opcional desde la interfaz)
    if ($IncludeJSearch -and $Config.ContainsKey("RapidApiKey") -and -not [string]::IsNullOrWhiteSpace($Config.RapidApiKey) -and $Config.ContainsKey("JSearchQueries")) {
        $headers = @{
            "X-RapidAPI-Key"  = $Config.RapidApiKey
            "X-RapidAPI-Host" = "jsearch.p.rapidapi.com"
        }
        foreach ($q in $Config.JSearchQueries) {
            & $log ("[JSearch] Buscando: '{0}'..." -f $q)
            try {
                $encodedQ = [uri]::EscapeDataString($q)
                $uri = "https://jsearch.p.rapidapi.com/search?query=${encodedQ}&page=1&num_pages=1&date_posted=week"
                $resp = Invoke-RestMethod -Uri $uri -Method Get -Headers $headers -TimeoutSec 30

                $matched = 0
                if (Get-SafePropValue -Object $resp -PropName "data") {
                    foreach ($item in $resp.data) {
                        $title = [string](Get-SafePropValue -Object $item -PropName "job_title")
                        if (-not (Test-IsRelevantTitle -Title $title -IncludeKeywords $IncludeList -ExcludeKeywords$ExcludeList)) { continue }

                        $city    = Get-SafePropValue -Object $item -PropName "job_city"
                        $state   = Get-SafePropValue -Object $item -PropName "job_state"
                        $country = Get-SafePropValue -Object $item -PropName "job_country"
                        $isRem   = Get-SafePropValue -Object $item -PropName "job_is_remote"

                        $locParts = @($city,$state, $country) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
                        $locStr   = if ($isRem) { "Remote (" + ($locParts -join ", ") + ")" } else { ($locParts -join ", ") }

                        $CollectedJobs += @{
                            source       = "JSearch"
                            title        = $title.Trim()
                            company_name = [string](Get-SafePropValue -Object $item -PropName "employer_name")
                            location     = $locStr.Trim()
                            description  = Clean-HtmlText -Html ([string](Get-SafePropValue -Object $item -PropName "job_description"))
                            link         = [string](Get-SafePropValue -Object $item -PropName "job_apply_link")
                        }
                        $matched++
                    }
                }
                & $log ("[JSearch] '{0}': {1} ofertas coincidentes." -f $q,$matched)
            }
            catch {
                & $log ("[JSearch] Error en consulta '{0}': {1}" -f $q,$_.Exception.Message)
            }
        }
    }
    elseif (-not $IncludeJSearch) {
        & $log "[JSearch] Omitido por selección en pantalla."
    }

    # 4. Deduplicar
    $UniqueJobs = @{}
    foreach ($job in $CollectedJobs) {
        $jid = Get-JobId -Job $job
        if (-not $SeenIds.Contains($jid) -and -not $UniqueJobs.ContainsKey($jid)) {
			$job["job_id"] = $jid
			$UniqueJobs[$jid] =$job
        }
    }

    & $log ("Total de ofertas únicas recolectadas: {0}" -f $UniqueJobs.Count)

    if ($UniqueJobs.Count -eq 0) {
        return @{
            Count    = 0
            MdPath   = $null
            JsonPath = $null
			Logs     = $LogMessages
        }
    }

    # 5. Exportar JSON y Markdown listo para subir a IA
    $Timestamp = Get-Date -Format "yyyyMMdd_HHmm"
    $OutJson   = Join-Path $PSScriptRoot ("ofertas_recolectadas_{0}.json" -f $Timestamp)
	$OutMd     = Join-Path $PSScriptRoot ("ofertas_para_ia_{0}.md" -f $Timestamp)

    $JobsList = @(
        foreach ($entry in $UniqueJobs.GetEnumerator()) {
            [PSCustomObject]$entry.Value
        }
    )

    $JobsList | ConvertTo-Json -Depth 5 | Out-File -FilePath $OutJson -Encoding UTF8

    $sb = New-Object System.Text.StringBuilder
	$totalJobs = @($JobsList).Count

    if ($Language -eq "English") {
        [void]$sb.AppendLine("# Remote Job Postings Evaluation")
        [void]$sb.AppendLine("Generated on: $(Get-Date -Format 'yyyy-MM-dd HH:mm') | Total postings: $totalJobs")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("## Instructions for the AI Assistant")
        [void]$sb.AppendLine("Analyze the following **$($JobsList.Count) job postings** against the candidate profile included below.")
        [void]$sb.AppendLine("1. Rate each posting on a scale from **1 to 10** based on its actual fit (role, 100% remote modality from Uruguay UTC-3, non-disqualifying requirements, and languages).")
        [void]$sb.AppendLine("2. Reject or flag as **Not viable (< 4/10)** any posting that requires exclusive US/EU residency or work authorization, on-site presence, or disqualifying licenses/requirements defined in the profile.")
        [void]$sb.AppendLine("3. Present a **summary table sorted from highest to lowest score** first (Score, Title, Company, Source, Location, Link, Key Reason).")
        [void]$sb.AppendLine("4. For all postings scoring **>= 7/10**, write a **ready-to-copy application draft / outreach message**.")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("---")
        [void]$sb.AppendLine("")

        if (-not [string]::IsNullOrWhiteSpace($ProfileText)) {
            [void]$sb.AppendLine("## Candidate Profile")
            [void]$sb.AppendLine($ProfileText)
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
        }

        [void]$sb.AppendLine("## Collected Job Postings")
        [void]$sb.AppendLine("")

        $n = 0
        foreach ($j in $JobsList) {$n++
            $descText = if ($j.description.Length -gt 3500) { $j.description.Substring(0, 3500) + "..." } else { $j.description }

            [void]$sb.AppendLine("### Posting #$n — $($j.title)")
            [void]$sb.AppendLine("- **Company:** $($j.company_name)")
            [void]$sb.AppendLine("- **Source:** $($j.source)")
            [void]$sb.AppendLine("- **Location:** $($j.location)")
            [void]$sb.AppendLine("- **Link:** $($j.link)")
            [void]$sb.AppendLine("- **ID:** ``$($j.job_id)``")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("**Description:**")
            [void]$sb.AppendLine($descText)
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
        }
    }
    else {
        [void]$sb.AppendLine("# Evaluación de Ofertas Laborales Remotas")
        [void]$sb.AppendLine("Generado el: $(Get-Date -Format 'yyyy-MM-dd HH:mm') | Total de ofertas: $totalJobs")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("## Instrucciones para el Asistente de IA")
        [void]$sb.AppendLine("Analiza las siguientes **$($JobsList.Count) ofertas laborales** frente al perfil del candidato incluido abajo.")
        [void]$sb.AppendLine("1. Clasifica cada oferta con un puntaje del **1 al 10** según su encaje real (rol, modalidad 100% remota desde Uruguay UTC-3, requisitos no excluyentes e idiomas).")
        [void]$sb.AppendLine("2. Descarta o marca como **No viable (< 4/10)** las que exijan residencia/permiso de trabajo exclusivo en EE. UU./UE, presencialidad o licencias/requisitos excluyentes definidos en el perfil.")
        [void]$sb.AppendLine("3. Preséntame primero una **tabla resumen ordenada de mayor a menor puntaje** (Puntaje, Título, Empresa, Fuente, Ubicación, Enlace, Motivo clave).")
		[void]$sb.AppendLine("4. Para todas las ofertas con puntaje **>= 7/10**, redacta un **borrador de postulación / mensaje de presentación** listo para copiar y pegar.")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("---")
        [void]$sb.AppendLine("")

        if (-not [string]::IsNullOrWhiteSpace($ProfileText)) {
            [void]$sb.AppendLine("## Perfil del Candidato")
            [void]$sb.AppendLine($ProfileText)
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
        }

        [void]$sb.AppendLine("## Listado de Ofertas Recolectadas")
        [void]$sb.AppendLine("")

        $n = 0
        foreach ($j in $JobsList) {
            $n++
            $descText = if ($j.description.Length -gt 3500) { $j.description.Substring(0, 3500) + "..." } else { $j.description }

            [void]$sb.AppendLine("### Oferta #$n — $($j.title)")
            [void]$sb.AppendLine("- **Empresa:** $($j.company_name)")
            [void]$sb.AppendLine("- **Fuente:** $($j.source)")
            [void]$sb.AppendLine("- **Ubicación:** $($j.location)")
            [void]$sb.AppendLine("- **Enlace:** $($j.link)")
            [void]$sb.AppendLine("- **ID:** ``$($j.job_id)``")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("**Descripción:**")
            [void]$sb.AppendLine($descText)
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine("---")
            [void]$sb.AppendLine("")
        }
    }

    [System.IO.File]::WriteAllText($OutMd, $sb.ToString(), (New-Object System.Text.UTF8Encoding($true)))

    return @{
        Count    = $totalJobs
        MdPath   = $OutMd
        JsonPath = $OutJson
		Logs     = $LogMessages
    }
}

# ==============================================================================
# INTERFAZ GRAFICA (WINDOWS FORMS)
# ==============================================================================

[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = "Recolector de Ofertas Remotas para IA"
$form.Size = New-Object System.Drawing.Size(660, 470)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false

# Selector de Perfil (.md)
$lblPerfil = New-Object System.Windows.Forms.Label
$lblPerfil.Text = "Perfil (.md):"
$lblPerfil.Location = New-Object System.Drawing.Point(16, 18)
$lblPerfil.Size = New-Object System.Drawing.Size(80, 22)
$form.Controls.Add($lblPerfil)

$cmbPerfil = New-Object System.Windows.Forms.ComboBox
$cmbPerfil.Location = New-Object System.Drawing.Point(100, 15)
$cmbPerfil.Size = New-Object System.Drawing.Size(270, 24)
$cmbPerfil.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$mdFiles = Get-ChildItem -Path $PSScriptRoot -Filter "*.md" -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike "ofertas_para_ia_*" }
foreach ($f in $mdFiles) { [void]$cmbPerfil.Items.Add($f.Name) }
if ($cmbPerfil.Items.Count -gt 0) { $cmbPerfil.SelectedIndex = 0 }
$form.Controls.Add($cmbPerfil)

$cmbConfig = New-Object System.Windows.Forms.ComboBox
$cmbConfig.Location = New-Object System.Drawing.Point(100, 46)
$cmbConfig.Size = New-Object System.Drawing.Size(270, 24)
$cmbConfig.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
$psdFiles = Get-ChildItem -Path $PSScriptRoot -Filter "config*.psd1" -ErrorAction SilentlyContinue
foreach ($f in $psdFiles) { [void]$cmbConfig.Items.Add($f.Name) }
if ($cmbConfig.Items.Count -gt 0) { $cmbConfig.SelectedIndex = 0 }
$form.Controls.Add($cmbConfig)

$cmbPerfil.Add_SelectedIndexChanged({
    if (-not $cmbPerfil.SelectedItem) { return }
    $profileFull = Join-Path $PSScriptRoot $cmbPerfil.SelectedItem.ToString()
    $matchedCfg  = Split-Path (Resolve-ProfileConfigPath -ProfilePath $profileFull) -Leaf
    $idx = $cmbConfig.Items.IndexOf($matchedCfg)
    if ($idx -ge 0) { $cmbConfig.SelectedIndex = $idx }
})

# Selector de Idioma
$lblIdioma = New-Object System.Windows.Forms.Label
$lblIdioma.Text = "Idioma:"
$lblIdioma.Location = New-Object System.Drawing.Point(390, 18)
$lblIdioma.Size = New-Object System.Drawing.Size(55, 22)
$form.Controls.Add($lblIdioma)

$cmbIdioma = New-Object System.Windows.Forms.ComboBox
$cmbIdioma.Location = New-Object System.Drawing.Point(450, 15)
$cmbIdioma.Size = New-Object System.Drawing.Size(175, 24)
$cmbIdioma.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
[void]$cmbIdioma.Items.AddRange(@("English", "Español"))
$cmbIdioma.SelectedIndex = 0
$form.Controls.Add($cmbIdioma)

# Opciones de ejecucion
$chkJSearch = New-Object System.Windows.Forms.CheckBox
$chkJSearch.Text = "Incluir JSearch (RapidAPI)"
$chkJSearch.Location = New-Object System.Drawing.Point(16, 78)
$chkJSearch.Size = New-Object System.Drawing.Size(195, 24)
$chkJSearch.Checked = $false
$form.Controls.Add($chkJSearch)

$chkIgnoreSeen = New-Object System.Windows.Forms.CheckBox
$chkIgnoreSeen.Text = "Ignorar seen_jobs.json (traer todas)"
$chkIgnoreSeen.Location = New-Object System.Drawing.Point(220, 78)
$chkIgnoreSeen.Size = New-Object System.Drawing.Size(225, 24)
$chkIgnoreSeen.Checked = $false
$form.Controls.Add($chkIgnoreSeen)

# Boton Ejecutar
$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = "Recolectar ofertas"
$btnRun.Location = New-Object System.Drawing.Point(450, 75)
$btnRun.Size = New-Object System.Drawing.Size(175, 30)
$btnRun.BackColor = [System.Drawing.Color]::FromArgb(30, 115, 190)
$btnRun.ForeColor = [System.Drawing.Color]::White
$btnRun.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$form.Controls.Add($btnRun)

# Cuadro de Log
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point(16, 114)
$txtLog.Size = New-Object System.Drawing.Size(609, 259)
$txtLog.Multiline = $true
$txtLog.ScrollBars = "Vertical"
$txtLog.ReadOnly = $true
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(24, 26, 31)
$txtLog.ForeColor = [System.Drawing.Color]::FromArgb(225, 230, 235)
$txtLog.Font = New-Object System.Drawing.Font("Consolas", 9)
$form.Controls.Add($txtLog)

# Botones inferiores
$btnOpenFolder = New-Object System.Windows.Forms.Button
$btnOpenFolder.Text = "Abrir carpeta"
$btnOpenFolder.Location = New-Object System.Drawing.Point(16, 385)
$btnOpenFolder.Size = New-Object System.Drawing.Size(130, 32)
$form.Controls.Add($btnOpenFolder)

$script:LastMdPath = $null
$btnOpenMd = New-Object System.Windows.Forms.Button
$btnOpenMd.Text = "Abrir archivo .md"
$btnOpenMd.Location = New-Object System.Drawing.Point(156, 385)
$btnOpenMd.Size = New-Object System.Drawing.Size(150, 32)
$btnOpenMd.Enabled = $false
$form.Controls.Add($btnOpenMd)

$btnCopyPath = New-Object System.Windows.Forms.Button
$btnCopyPath.Text = "Copiar ruta del .md"
$btnCopyPath.Location = New-Object System.Drawing.Point(316, 385)
$btnCopyPath.Size = New-Object System.Drawing.Size(150, 32)
$btnCopyPath.Enabled = $false
$form.Controls.Add($btnCopyPath)

function Append-GuiLog {
    param([string]$Message)
    $txtLog.AppendText(("[{0}] {1}`r`n" -f (Get-Date -Format "HH:mm:ss"), $Message))
    $txtLog.SelectionStart = $txtLog.Text.Length
    $txtLog.ScrollToCaret()
    [System.Windows.Forms.Application]::DoEvents()
}

$btnOpenFolder.Add_Click({
    Start-Process explorer.exe -ArgumentList $PSScriptRoot
})

$btnOpenMd.Add_Click({
    if ($script:LastMdPath -and (Test-Path $script:LastMdPath)) {
        Start-Process notepad.exe -ArgumentList $script:LastMdPath
    }
})

$btnCopyPath.Add_Click({
    if ($script:LastMdPath) {
        [System.Windows.Forms.Clipboard]::SetText($script:LastMdPath)
        Append-GuiLog "Ruta copiada al portapapeles."
    }
})

$btnRun.Add_Click({
    $btnRun.Enabled = $false
    $btnOpenMd.Enabled = $false
    $btnCopyPath.Enabled = $false
    $txtLog.Clear()

    try {
        $selectedProfile = if ($cmbPerfil.SelectedItem) { Join-Path $PSScriptRoot $cmbPerfil.SelectedItem.ToString() } else { $null }
		$selectedConfig  = if ($cmbConfig.SelectedItem) { Join-Path $PSScriptRoot $cmbConfig.SelectedItem.ToString() } else { "" }
        $langChoice      = $cmbIdioma.SelectedItem.ToString()
        $useJSearch      = $chkJSearch.Checked
        $ignoreSeen      = $chkIgnoreSeen.Checked

        Append-GuiLog ("Iniciando recoleccion | Perfil: {0} | Idioma: {1}" -f (Split-Path $selectedProfile -Leaf), $langChoice)

        $res = Start-JobCollection `
			-SelectedProfilePath $selectedProfile `
			-SelectedConfigPath $selectedConfig `
			-Language $langChoice `
			-IncludeJSearch $useJSearch `
			-IgnoreSeenHistory $ignoreSeen
		
		$resLogs  = Get-SafePropValue -Object $res -PropName "Logs"
        $rawCount  = Get-SafePropValue -Object $res -PropName "Count"
        $rawMd     = Get-SafePropValue -Object $res -PropName "MdPath"
        
		$resCount = 0
        if ($null -ne $rawCount) { $resCount = [int]$rawCount }

        $resMd = ""
        if ($null -ne $rawMd) { $resMd = [string]$rawMd }
		
		if ($resLogs) {
            foreach ($line in $resLogs) {
                Append-GuiLog $line
            }
        }
	
        if ($resCount -gt 0 -and -not [string]::IsNullOrWhiteSpace($resMd) -and (Test-Path $resMd)) {
            $script:LastMdPath = $resMd
            $btnOpenMd.Enabled = $true
            $btnCopyPath.Enabled = $true
            Append-GuiLog ("Listo! Se exportaron {0} ofertas en: {1}" -f $resCount, (Split-Path $resMd -Leaf))
        }
        else {
            Append-GuiLog "Finalizado sin ofertas nuevas para exportar."
        }
    }
    catch {
        $resVar = Get-Variable -Name "res" -Scope Local -ErrorAction SilentlyContinue
        $tipo   = if ($resVar -and $null -ne $resVar.Value) { $resVar.Value.GetType().FullName } else { "NO_SET_OR_NULL" }
		Append-GuiLog ("ERROR ({0} @ línea {1}): {2}" -f $tipo, $_.InvocationInfo.ScriptLineNumber, $_.Exception.Message)
    }
    finally {
        $btnRun.Enabled = $true
    }
})

$form.TopMost = $true
$form.Add_Shown({ $form.Activate(); $form.TopMost = $false })
[void]$form.ShowDialog()