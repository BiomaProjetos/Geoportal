# Geoportal Bioma — empacota as bases do QGIS com o nome que o geoportal espera.
#
# Como usar (no Windows):
#   1. Clique com o botão direito neste arquivo > "Executar com o PowerShell"
#      ou, no PowerShell:  powershell -ExecutionPolicy Bypass -File .\empacotar-bases.ps1
#   2. Os zips ficam em  BASES GERAL\GEOPORTAL_BASES  (o registro da execução fica em  empacotar-bases.log)
#   3. Copie todos os zips dessa pasta para  /opt/geoportal/dados/bases/  na VPS (WinSCP)
#      e rode na VPS:  cd /opt/geoportal && bash scripts/importar-bases.sh
#
# Uso consolidado, autorizações de desmate e CAR (estadual e validado) são pegos da pasta datada mais nova
# (as que o atualizar-bases-sema.ps1 cria). Para as demais, mude o caminho na tabela abaixo.

$ErrorActionPreference = "Stop"
$GERAL = "C:\Users\Gian Lima\Desktop\BIOMA ENGENHARIA\BASES GERAL"
$SEMA  = "C:\Users\Gian Lima\Documents\BasesSEMA-MT"
$EMB   = "$SEMA\EMBARGO\EMBARGO_ATUALIZADO"
$SAIDA = "$GERAL\GEOPORTAL_BASES"
$LOG   = "$GERAL\empacotar-bases.log"

# Pega a versão mais nova (pasta criada por último) de uma base que fica em pastas datadas.
function Mais-Recente($raiz, $padrao, $arquivo) {
  $pastas = Get-ChildItem -Path (Join-Path $raiz $padrao) -Directory -ErrorAction SilentlyContinue |
            Sort-Object CreationTime -Descending
  foreach ($p in $pastas) {
    $f = Get-ChildItem -LiteralPath $p.FullName -Recurse -File -Filter $arquivo -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { return $f.FullName }
  }
  return (Join-Path $raiz "$padrao\$arquivo")
}

# slug do geoportal  =>  shapefile (.shp) ou zip pronto
$bases = [ordered]@{
  "embargo_sema"        = "$EMB\AREAS_EMBARGADAS_SEMA.shp"
  "embargo_siga"        = "$EMB\AREA_EMBARGADA_SIGA_POLIGONO.shp"
  "embargo_siga_ponto"  = "$EMB\AREA_EMBARGADA_SIGA_PONTO.shp"
  "desembargo_sema"     = "$EMB\AREAS_DESEMBARGADAS_SEMA.shp"
  "desembargo_siga"     = "$EMB\AREAS_DESEMBARGADAS_SIGA_POLIGONO.shp"
  "embargo_ibama"       = "$EMB\adm_embargos_ibama_a.shp"
  "embargo_icmbio"      = "$EMB\embargos_icmbio.shp"
  "auto_infracao_sema"  = "$EMB\AUTOS_DE_INFRACAO_SIGA_POLIGONO.shp"
  "uso_consolidado"     = (Mais-Recente "$SEMA" "USO_CONSOLIDADO_*" "USO_CONSOLIDADO.shp")
  "radam"               = "$GERAL\VEGETACAO_RADAMBRASIL\VEGETACAO_RADAMBRASIL.shp"
  "arl_lau"             = "$GERAL\BASES\BASE_ARL_LAU_SEMA.shp"
  "autorizacao_desmate" = (Mais-Recente "$GERAL" "AUTORIZACAO_DESMATE_SEMA (*)" "AUTORIZACAO_DESMATE_SEMA.shp")
  "unidade_conservacao" = "$GERAL\BASES\BASE_UC_SEMA.shp"
  "uc_amortecimento"    = "$GERAL\BASES\BASE_UC_AMORTECIMENTO_SEMA.shp"
  "assentamento"        = "$GERAL\BASES\BASE_ASSENTAMENTO_INCRA.shp"
  "quilombola"          = "$GERAL\BASES\BASE_QUILOMBOLA_ITERMAT.shp"
  "sigef"               = "$GERAL\Sigef Privado_MT (nov_2025)\Sigef Privado_MT.shp"
  "snci"                = "$GERAL\Imóvel certificado SNCI Privado_MT\Imóvel certificado SNCI Privado_MT.shp"
  "car_estadual"        = (Mais-Recente "$GERAL" "MVW_REQUERIMENTO_ATP (*)" "MVW_REQUERIMENTO_ATP.shp")
  "car_validado"        = (Mais-Recente "$GERAL" "CAR_VALIDADO(*)" "CAR_ATP.shp")
  "simcar_avn"          = "$SEMA\CAR_DIGITAL\SIMCAR_D_AVN.shp"
  "simcar_ac"           = "$SEMA\CAR_DIGITAL\SIMCAR_D_AREA_CONSOLIDADA.shp"
  "simcar_auas"         = "$SEMA\CAR_DIGITAL\SIMCAR_D_AUAS.shp"
}

try {
  New-Item -ItemType Directory -Force -Path $SAIDA | Out-Null
  Start-Transcript -LiteralPath $LOG -Force | Out-Null
  Write-Host "PowerShell $($PSVersionTable.PSVersion) - saída em $SAIDA"
  # Copia lendo com compartilhamento: funciona mesmo com o arquivo aberto no QGIS.
  function Copiar-Aberto($de, $para) {
    $in = [IO.File]::Open($de, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
    try { $out = [IO.File]::Create($para); try { $in.CopyTo($out) } finally { $out.Close() } } finally { $in.Close() }
  }
  $TMP = Join-Path $env:TEMP "geoportal_empacotar"
  $ok = 0; $pulados = 0; $faltam = @(); $erros = @()
  foreach ($slug in $bases.Keys) {
    $origem = $bases[$slug]
    $destino = Join-Path $SAIDA "$slug.zip"
    if (-not (Test-Path -LiteralPath $origem)) { $faltam += "$slug  ($origem)"; continue }
    if ((Test-Path -LiteralPath $destino) -and (Get-Item -LiteralPath $destino).Length -gt 0 -and
        (Get-Item -LiteralPath $destino).LastWriteTime -gt (Get-Item -LiteralPath $origem).LastWriteTime) {
      Write-Host ("   {0,-20} já empacotado" -f $slug) -ForegroundColor DarkGray; $pulados++; continue
    }
    Write-Host ("-> {0,-20} {1}" -f $slug, (Split-Path $origem -Leaf))
    try {
      if ($origem.ToLower().EndsWith(".zip")) {
        Copiar-Aberto $origem $destino
      } else {
        $pasta = Split-Path $origem -Parent
        $nome  = [IO.Path]::GetFileNameWithoutExtension($origem)
        $partes = Get-ChildItem -LiteralPath $pasta -File | Where-Object {
          $_.BaseName -eq $nome -and $_.Extension -match '^\.(shp|shx|dbf|prj|cpg|qix|sbn|sbx)$' }
        if (Test-Path -LiteralPath $TMP) { Remove-Item -LiteralPath $TMP -Recurse -Force }
        New-Item -ItemType Directory -Path $TMP | Out-Null
        foreach ($f in $partes) { Copiar-Aberto $f.FullName (Join-Path $TMP $f.Name) }
        if (Test-Path -LiteralPath $destino) { Remove-Item -LiteralPath $destino -Force }
        Compress-Archive -Path (Join-Path $TMP "*") -DestinationPath $destino -CompressionLevel Optimal
        Remove-Item -LiteralPath $TMP -Recurse -Force
      }
      $ok++
    } catch {
      Write-Host ("   ERRO em {0}: {1}" -f $slug, $_.Exception.Message) -ForegroundColor Red
      $erros += $slug
      if (Test-Path -LiteralPath $destino) { Remove-Item -LiteralPath $destino -Force -ErrorAction SilentlyContinue }
    }
  }

  Write-Host ""
  Write-Host "$ok bases empacotadas agora, $pulados já estavam prontas - pasta: $SAIDA" -ForegroundColor Green
  if ($erros.Count) { Write-Host ("Com erro (rode de novo; se repetir, feche o QGIS): " + ($erros -join ", ")) -ForegroundColor Red }
  if ($faltam.Count) {
    Write-Host "Não encontrei (confira o caminho na tabela do script):" -ForegroundColor Yellow
    $faltam | ForEach-Object { Write-Host "   $_" }
  }
  Write-Host ""
  Write-Host "Próximo passo: copie os zips para /opt/geoportal/dados/bases/ na VPS e rode  bash scripts/importar-bases.sh"

}
catch {
  Write-Host ""
  Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
  Write-Host "Linha $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())" -ForegroundColor Red
}
finally {
  try { Stop-Transcript | Out-Null } catch {}
  if (-not $env:SEM_PAUSA) { Read-Host "Pressione Enter para fechar" }
}
