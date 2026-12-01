# Atualiza as bases da SEMA-MT (Geoportal SEMA / GeoServer) usadas no QGIS e no Geoportal Bioma.
#
#   - Embargos, desembargos e autos SEMA/SIGA (17 camadas)  -> BasesSEMA-MT\EMBARGO\EMBARGO_ATUALIZADO
#       (a versão anterior vai para BasesSEMA-MT\EMBARGO\ANTERIOR_<data>; IBAMA e ICMBio ficam como estão)
#   - Uso consolidado               -> BasesSEMA-MT\USO_CONSOLIDADO_<data>
#   - Autorizações de desmate       -> BASES GERAL\AUTORIZACAO_DESMATE_SEMA (<data>)
#   - CAR estadual (MVW_REQ_ATP)    -> BASES GERAL\MVW_REQUERIMENTO_ATP (<data>)
#   - CAR validado (CAR_ATP)        -> BASES GERAL\CAR_VALIDADO(<data>)
#
# As versões antigas não são apagadas. A authkey é lida do atualizar_bases.py (não fica copiada aqui).
# Registro da execução: BasesSEMA-MT\LOGS_ATUALIZACAO\sema_<data_hora>.log

param([switch]$SemPausa)

$ErrorActionPreference = "Stop"
$SEMA  = "C:\Users\Gian Lima\Documents\BasesSEMA-MT"
$GERAL = "C:\Users\Gian Lima\Desktop\BIOMA ENGENHARIA\BASES GERAL"
$LOGS  = "$SEMA\LOGS_ATUALIZACAO"
$DATA  = Get-Date -Format "dd_MM_yy"
$STAMP = Get-Date -Format "yyyyMMdd_HHmmss"
$TMP   = Join-Path $env:TEMP "bases_sema_$STAMP"

$CAMADAS_EMBARGO = @(
  "AREAS_DESEMBARGADAS_SEMA", "AREAS_DESEMBARGADAS_SIGA_POLIGONO", "AREAS_DESEMBARGADAS_SIGA_PONTO",
  "AREAS_EMBARGADAS_SEMA", "AREA_EMBARGADA_SIGA_POLIGONO", "AREA_EMBARGADA_SIGA_PONTO",
  "AUTOS_DE_INFRACAO_SIGA_POLIGONO", "AUTOS_DE_INFRACAO_SIGA_PONTO",
  "AUTOS_TERMOS_AUTO_INSPECAO", "AUTOS_TERMOS_NOTIFICACAO", "AUTOS_TERMOS_TERMO_APREENSAO",
  "AUTOS_TERMOS_TERMO_DEPOSITO", "AUTOS_TERMOS_TERMO_DEST_INUT", "AUTOS_TERMOS_TERMO_SOLTURA",
  "TDAD_FISCALIZACAO_AUTO_DE_INFRACAO", "TDAD_FISCALIZACAO_AUTO_DE_INSPECAO", "TDAD_FISCALIZACAO_TERMO_DE_EMBARGO"
)

# typename no GeoServer  =>  pasta de destino
$GRANDES = [ordered]@{
  "Geoportal:USO_CONSOLIDADO"          = "$SEMA\USO_CONSOLIDADO_$DATA"
  "Geoportal:AUTORIZACAO_DESMATE_SEMA" = "$GERAL\AUTORIZACAO_DESMATE_SEMA ($DATA)"
  "Geoportal:MVW_REQUERIMENTO_ATP"     = "$GERAL\MVW_REQUERIMENTO_ATP ($DATA)"
  "Geoportal:CAR_ATP"                  = "$GERAL\CAR_VALIDADO($DATA)"
}

function Contar-Feicoes($shp) {
  try {
    $info = & $script:OGRINFO -so -al -ro $shp 2>$null | Select-String "Feature Count:" | Select-Object -First 1
    if ($info) { return ($info.ToString() -replace '\D', '') }
  } catch {}
  return "?"
}

function Baixar-Ogr($camada, $pasta) {
  $shp = Join-Path $pasta "$camada.shp"
  for ($t = 1; $t -le 3; $t++) {
    Get-ChildItem -LiteralPath $pasta -File | Where-Object { $_.BaseName -eq $camada } | Remove-Item -Force
    $p = Start-Process -FilePath $script:OGR -NoNewWindow -Wait -PassThru -ArgumentList @(
      '-f', '"ESRI Shapefile"', "`"$shp`"", "`"WFS:$($script:WFS_OWS)`"", $camada, '-overwrite', '-skipfailures',
      '-lco', 'ENCODING=UTF-8')
    if ($p.ExitCode -eq 0 -and (Test-Path -LiteralPath $shp)) {
      Write-Host ("   OK  {0,-38} {1} feições" -f $camada, (Contar-Feicoes $shp)) -ForegroundColor Green
      return $true
    }
    Write-Host "   falhou $camada (tentativa $t/3)" -ForegroundColor Yellow
    if ($t -lt 3) { Start-Sleep -Seconds 30 }
  }
  return $false
}

function Baixar-Zip($typename, $destino) {
  $nome = $typename.Split(":")[1]
  $zip = Join-Path $TMP "$nome.zip"
  $url = "https://geo.sema.mt.gov.br/geoserver/wfs?authkey=$($script:KEY)&request=getfeature&service=wfs&version=1.0.0&typename=$typename&outputformat=SHAPE-ZIP"
  for ($t = 1; $t -le 3; $t++) {
    Write-Host "-> $nome (tentativa $t/3) ... pode demorar"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    & curl.exe -sS -L --fail --connect-timeout 60 --max-time 7200 -o $zip $url
    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $zip)) {
      $fs = [IO.File]::OpenRead($zip); $b = New-Object byte[] 2; [void]$fs.Read($b, 0, 2); $fs.Close()
      if ($b[0] -eq 0x50 -and $b[1] -eq 0x4B) {
        if (Test-Path -LiteralPath $destino) { $destino = "$destino-$STAMP" }
        New-Item -ItemType Directory -Force -Path $destino | Out-Null
        Expand-Archive -LiteralPath $zip -DestinationPath $destino -Force
        Get-ChildItem -LiteralPath $destino -File | ForEach-Object { $_.LastWriteTime = Get-Date }
        Copy-Item -LiteralPath $zip -Destination "$destino.zip" -Force
        $shp = Get-ChildItem -LiteralPath $destino -Filter *.shp | Select-Object -First 1
        $mb = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 1)
        Write-Host ("   OK  {0,-38} {1} feições ({2} MB) -> {3}" -f $nome, (Contar-Feicoes $shp.FullName), $mb, $destino) -ForegroundColor Green
        return $true
      }
      $txt = (Get-Content -LiteralPath $zip -Raw -ErrorAction SilentlyContinue)
      if ($txt.Length -gt 400) { $txt = $txt.Substring(0, 400) }
      Write-Host "   a SEMA respondeu com erro em vez de zip: $txt" -ForegroundColor Yellow
    } else {
      Write-Host "   download falhou (curl $LASTEXITCODE)" -ForegroundColor Yellow
    }
    if ($t -lt 3) { Start-Sleep -Seconds 60 }
  }
  return $false
}

$falhas = @()
try {
  New-Item -ItemType Directory -Force -Path $LOGS, $TMP | Out-Null
  Start-Transcript -LiteralPath "$LOGS\sema_$STAMP.log" -Force | Out-Null

  $qgis = Get-ChildItem "C:\Program Files\QGIS*\bin\ogr2ogr.exe" -ErrorAction SilentlyContinue |
          Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $qgis) { throw "Não achei o ogr2ogr.exe do QGIS em C:\Program Files\QGIS*\bin" }
  $script:OGR = $qgis.FullName
  $script:OGRINFO = Join-Path $qgis.DirectoryName "ogrinfo.exe"
  $env:PATH = "$($qgis.DirectoryName);$env:PATH"

  $py = Get-Content -LiteralPath "$SEMA\atualizar_bases.py" -Raw
  if ($py -notmatch 'authkey=([0-9a-fA-F-]{36})') { throw "Não achei a authkey no atualizar_bases.py" }
  $script:KEY = $Matches[1]
  $script:WFS_OWS = "https://geo.sema.mt.gov.br/geoserver/ows?authkey=$($script:KEY)"
  Write-Host "QGIS: $($qgis.DirectoryName)   data da versão: $DATA" -ForegroundColor Cyan

  # ---------- 1. Embargos / autos SEMA e SIGA ----------
  Write-Host ""; Write-Host "=== EMBARGOS E AUTOS SEMA/SIGA ===" -ForegroundColor Cyan
  $novo = "$SEMA\EMBARGO\_NOVO_$STAMP"
  New-Item -ItemType Directory -Force -Path $novo | Out-Null
  $okEmb = 0
  foreach ($c in $CAMADAS_EMBARGO) { if (Baixar-Ogr $c $novo) { $okEmb++ } else { $falhas += $c } }

  if ($okEmb -eq $CAMADAS_EMBARGO.Count) {
    $atual = "$SEMA\EMBARGO\EMBARGO_ATUALIZADO"
    $anterior = "$SEMA\EMBARGO\ANTERIOR_$DATA"
    if (Test-Path -LiteralPath $anterior) { $anterior = "$anterior-$STAMP" }
    New-Item -ItemType Directory -Force -Path $anterior | Out-Null
    Get-ChildItem -LiteralPath $atual -File | Where-Object { $CAMADAS_EMBARGO -contains $_.BaseName -or
        $CAMADAS_EMBARGO -contains ($_.Name -replace '\.shp\.xml$', '') } | Move-Item -Destination $anterior -Force
    Get-ChildItem -LiteralPath $novo -File | Move-Item -Destination $atual -Force
    Remove-Item -LiteralPath $novo -Recurse -Force
    Write-Host "Embargos substituídos em EMBARGO_ATUALIZADO (anteriores em $anterior)" -ForegroundColor Green
  } else {
    Write-Host "Embargos: $okEmb de $($CAMADAS_EMBARGO.Count) baixados — NÃO substituí a pasta atual. Baixados ficaram em $novo" -ForegroundColor Red
  }

  # ---------- 2. Bases grandes (SHAPE-ZIP, mesmo pedido do Geoportal SEMA) ----------
  Write-Host ""; Write-Host "=== USO CONSOLIDADO, AUTORIZAÇÕES E CAR ===" -ForegroundColor Cyan
  foreach ($tn in $GRANDES.Keys) { if (-not (Baixar-Zip $tn $GRANDES[$tn])) { $falhas += $tn } }

  Write-Host ""
  if ($falhas.Count) { Write-Host ("FALHARAM: " + ($falhas -join ", ")) -ForegroundColor Red }
  else { Write-Host "TUDO ATUALIZADO." -ForegroundColor Green }
}
catch {
  Write-Host ""; Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host "Linha $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())" -ForegroundColor Red
  $falhas += "erro geral"
}
finally {
  if (Test-Path -LiteralPath $TMP) { Remove-Item -LiteralPath $TMP -Recurse -Force -ErrorAction SilentlyContinue }
  try { Stop-Transcript | Out-Null } catch {}
  if (-not $SemPausa) { Read-Host "Pressione Enter para fechar" }
}
if ($falhas.Count) { exit 1 } else { exit 0 }
