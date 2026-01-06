WITH 
-- 1. Definição da tabela
tabela AS (
    SELECT * FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
),

-- 2. Data de corte (Hoje)
ultima_referencia_geral AS (
    SELECT 
        MAX(CAST(CONCAT(ano_competencia, '-', mes_competencia, '-01') AS DATE)) AS data_maxima_base
    FROM tabela
    WHERE ano_competencia >= 2024
),

-- 3. Filtragem e Categorização Inicial
dados_base AS (
    SELECT 
        estabelecimento_nome_fantasia,
        cpf,
        CASE 
            WHEN UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' THEN 'Médico'
            WHEN UPPER(cbo) LIKE '%ENFERMEIRO%' THEN 'Enfermeiro'
            WHEN UPPER(cbo) LIKE '%AGENTE%' THEN 'Agente'
            ELSE 'Outros'
        END AS tipo_profissional,
        CAST(CONCAT(ano_competencia, '-', mes_competencia, '-01') AS DATE) AS data_referencia
    FROM tabela
    WHERE ano_competencia >= 2024
      AND estabelecimento_sms_indicador = 1
      AND (UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' OR UPPER(cbo) LIKE '%ENFERMEIRO%' OR UPPER(cbo) LIKE '%AGENTE%')
),

-- 4. LAG E CÁLCULO DE GAPS (A "Mágica" da tolerância)
calculo_gaps AS (
    SELECT 
        *,
        -- Pega a data do registro anterior desse mesmo cpf nessa unidade
        LAG(data_referencia) OVER (PARTITION BY estabelecimento_nome_fantasia, cpf, tipo_profissional ORDER BY data_referencia) AS data_anterior
    FROM dados_base
),

-- 5. IDENTIFICAÇÃO DE NOVOS PERÍODOS
flag_novos_periodos AS (
    SELECT 
        *,
        -- Se a diferença for > 2 (ex: Jan para Abril = 3), houve uma ausência >= 2 meses (Fev e Mar).
        -- Se for nulo (primeiro registro), marca como inicio (1).
        CASE 
            WHEN data_anterior IS NULL THEN 1
            WHEN DATE_DIFF(data_referencia, data_anterior, MONTH) > 2 THEN 1 
            ELSE 0 
        END AS inicio_novo_periodo
    FROM calculo_gaps
),

-- 6. CRIAÇÃO DO ID DO PERÍODO
dados_com_ids AS (
    SELECT 
        *,
        -- Soma cumulativa dos flags cria um ID único para cada "tiro" de trabalho
        SUM(inicio_novo_periodo) OVER (PARTITION BY estabelecimento_nome_fantasia, cpf, tipo_profissional ORDER BY data_referencia) AS id_periodo
    FROM flag_novos_periodos
),

-- 7. CONSOLIDAÇÃO DOS PERÍODOS (Início, Fim e Duração)
periodos_consolidados AS (
    SELECT 
        estabelecimento_nome_fantasia,
        tipo_profissional,
        cpf,
        id_periodo,
        MIN(data_referencia) AS inicio_periodo,
        MAX(data_referencia) AS fim_periodo,
        
        -- MESES NÃO CONSECUTIVOS (Quantas vezes ele realmente apareceu na folha nesse periodo)
        COUNT(*) AS qtd_meses_presente_real,
        
        -- MESES CONSECUTIVOS (Duração temporal do vínculo, ignorando buraco de 1 mês)
        DATE_DIFF(MAX(data_referencia), MIN(data_referencia), MONTH) + 1 AS duracao_vinculo_meses
    FROM dados_com_ids
    GROUP BY 1, 2, 3, 4
),

-- 8. ANÁLISE POR PROFISSIONAL (Consolidando se saiu ou não baseada na regra de 2 meses)
analise_profissional AS (
    SELECT 
        p.estabelecimento_nome_fantasia,
        p.tipo_profissional,
        p.cpf,
        
        -- Médias individuais 
        AVG(p.duracao_vinculo_meses) AS media_meses_consecutivos_prof,
        SUM(p.qtd_meses_presente_real) AS total_meses_n_consecutivos_prof,
        
        -- Define se saiu
        MAX(p.fim_periodo) AS ultima_presenca_geral,
        CASE 
            WHEN DATE_DIFF(g.data_maxima_base, MAX(p.fim_periodo), MONTH) > 2 THEN 1 
            ELSE 0 
        END AS indicativo_saida
    FROM periodos_consolidados p
    CROSS JOIN ultima_referencia_geral g
    GROUP BY 1, 2, 3, g.data_maxima_base
),

-- 9. (NOVO) Consolidação por Unidade
metricas_por_unidade AS (
    SELECT 
        estabelecimento_nome_fantasia,
        tipo_profissional,
        COUNT(cpf) AS total_profissionais,
        SUM(indicativo_saida) AS qtd_saidas_consolidada,
        AVG(media_meses_consecutivos_prof) AS media_meses_consecutivos,
        AVG(total_meses_n_consecutivos_prof) AS media_meses_n_consecutivos
    FROM analise_profissional
    GROUP BY 1, 2
),

-- 10. (NOVO) Consolidação TOTAL (Média da Rede)
metricas_total_rede AS (
    SELECT 
        '-- TOTAL DA REDE (MÉDIA GERAL) --' AS estabelecimento_nome_fantasia,
        tipo_profissional,
        COUNT(cpf) AS total_profissionais,
        SUM(indicativo_saida) AS qtd_saidas_consolidada,
        AVG(media_meses_consecutivos_prof) AS media_meses_consecutivos,
        AVG(total_meses_n_consecutivos_prof) AS media_meses_n_consecutivos
    FROM analise_profissional
    GROUP BY 2 -- Agrupa apenas por tipo_profissional
)

-- 11. Resultado Final (União das Unidades + Total)
SELECT 
    estabelecimento_nome_fantasia,
    tipo_profissional,
    total_profissionais,
    qtd_saidas_consolidada,
    
    -- % de Rotatividade
    ROUND(100.0 * qtd_saidas_consolidada / NULLIF(total_profissionais, 0), 2) AS pct_rotatividade_ajustada,

    -- Variável: Meses Consecutivos 
    ROUND(media_meses_consecutivos, 1) AS media_meses_consecutivos,

    -- Variável: Meses Não Consecutivos 
    ROUND(media_meses_n_consecutivos, 1) AS media_meses_n_consecutivos

FROM (
    SELECT * FROM metricas_por_unidade
    UNION ALL
    SELECT * FROM metricas_total_rede
) subquery
ORDER BY 
    -- Ordenação personalizada para jogar o total para o topo ou base
    CASE WHEN estabelecimento_nome_fantasia LIKE '%TOTAL%' THEN 0 ELSE 1 END,
    pct_rotatividade_ajustada DESC;