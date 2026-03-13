
/* ============================
   SCHEMAS
Setor	Schema
Compras	com
Contabilidade	ctb
Custos	cus
Desenvolvimento	dev
Diretoria	dir
Financeiro	fin
Marketing	mkt
Planejamento de Demanda / Operações	pdo
Processos	prc
Recursos Humanos	rh
Tecnologia da Informação	ti
Vendas	ven
Acabamento	acb
Almoxarifado	alm
Colagem	col
Corte e Vinco	cvi
Demanda Operação	dop
Destaque	dst
Expedição	exp
Faturamento	fat
Guilhotina	gui
Laboratório de Tintas	lbt
Logística	log
Manutenção	man
Offset	off
PCP	pcp
Performance	prf
Pre Press	pre
Qualidade	qld
Revisão	rev
Excelencia Operacional	eop
Produção    prd
============================ */

/* ============================
   PARAMETROS
============================ */

DECLARE @LoginName SYSNAME =  ''-- Preencha com o CG Ex: N'Ibratec\CG_SUPERV_PERF_INDUS_01';
DECLARE @UserName SYSNAME = @LoginName;
DECLARE @SchemaName SYSNAME = '' -- Preencha com o Departamento. EX: N'prd';
DECLARE @RoleName SYSNAME = '' -- preencha com o Departamento_Cargo Ex: N'eop_supervisor';
DECLARE @MemberName SYSNAME = @LoginName -- Ex: N'Ibratec\CG_SUPERV_PERF_INDUS_01';
DECLARE @ObjectName SYSNAME = ''-- Preencha com o nome da View . Ex: N'view_usr_materiais_estruturas';
DECLARE @UserTest SYSNAME = '' -- Preencha com o nome do usuario solicitante N'IBRATEC\jose.ramalho';

DECLARE @SchemaNameProp SYSNAME;
DECLARE @SQL NVARCHAR(MAX);
DECLARE @LoginExecutor SYSNAME = ORIGINAL_LOGIN();

/* ============================
   TABELA DE LOG
============================ */

DECLARE @Log TABLE (
    DataExecucao DATETIME DEFAULT GETDATE(),
    Etapa VARCHAR(50),
    Mensagem VARCHAR(500)
);

/* ============================
   1 - LOGIN
============================ */

IF NOT EXISTS (SELECT 1 FROM sys.server_principals WHERE name = @LoginName)
BEGIN
    SET @SQL = N'CREATE LOGIN [' + @LoginName + N'] FROM WINDOWS;';
    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'LOGIN','Login criado: ' + @LoginName);
END
ELSE
    INSERT INTO @Log VALUES (GETDATE(),'LOGIN','Login já existe: ' + @LoginName);

/* ============================
   2 - USER
============================ */

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = @UserName)
BEGIN
    SET @SQL = N'CREATE USER [' + @UserName + N'] FOR LOGIN [' + @LoginName + N'];';
    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'USER','User criado: ' + @UserName);
END
ELSE
    INSERT INTO @Log VALUES (GETDATE(),'USER','User já existe: ' + @UserName);

/* ============================
   3 - SCHEMA
============================ */

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = @SchemaName)
BEGIN
    SET @SQL = N'CREATE SCHEMA [' + @SchemaName + N'] AUTHORIZATION dbo;';
    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'SCHEMA','Schema criado: ' + @SchemaName);
END
ELSE
    INSERT INTO @Log VALUES (GETDATE(),'SCHEMA','Schema já existe: ' + @SchemaName);

/* ============================
   4 - ROLE
============================ */

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = @RoleName AND type = 'R')
BEGIN
    SET @SQL = N'CREATE ROLE [' + @RoleName + N'];';
    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'ROLE','Role criada: ' + @RoleName);
END
ELSE
    INSERT INTO @Log VALUES (GETDATE(),'ROLE','Role já existe: ' + @RoleName);

/* ============================
   5 - ADD MEMBER
============================ */

IF NOT EXISTS (
    SELECT 1
    FROM sys.database_role_members drm
    JOIN sys.database_principals r ON drm.role_principal_id = r.principal_id
    JOIN sys.database_principals m ON drm.member_principal_id = m.principal_id
    WHERE r.name = @RoleName AND m.name = @MemberName
)
BEGIN
    SET @SQL = N'ALTER ROLE [' + @RoleName + N'] ADD MEMBER [' + @MemberName + N'];';
    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'ROLE MEMBER','Member adicionado: ' + @MemberName);
END
ELSE
    INSERT INTO @Log VALUES (GETDATE(),'ROLE MEMBER','Member já pertence à role');

/* ============================
   6 - DESCOBRIR SCHEMA DA VIEW
============================ */

SELECT @SchemaNameProp = s.name
FROM sys.views v
JOIN sys.schemas s ON v.schema_id = s.schema_id
WHERE v.name = @ObjectName;

IF @SchemaNameProp IS NULL
BEGIN
    INSERT INTO @Log VALUES (GETDATE(),'VIEW','View não encontrada: ' + @ObjectName);
END
ELSE
BEGIN
    INSERT INTO @Log VALUES (GETDATE(),'VIEW','Schema identificado: ' + @SchemaNameProp);

    /* ============================
       7 - GRANT SELECT
    ============================ */

    IF NOT EXISTS (
        SELECT 1
        FROM sys.database_permissions p
        JOIN sys.database_principals dp
            ON p.grantee_principal_id = dp.principal_id
        WHERE dp.name = @RoleName
          AND p.major_id = OBJECT_ID(QUOTENAME(@SchemaNameProp) + '.' + QUOTENAME(@ObjectName))
          AND p.permission_name = 'SELECT'
          AND p.state IN ('G','W')
    )
    BEGIN
        SET @SQL = N'GRANT SELECT ON OBJECT::[' 
                 + @SchemaNameProp + N'].[' 
                 + @ObjectName + N'] TO [' 
                 + @RoleName + N'];';

        EXEC sp_executesql @SQL;

        INSERT INTO @Log VALUES (GETDATE(),'GRANT','SELECT concedido na view');
    END
    ELSE
        INSERT INTO @Log VALUES (GETDATE(),'GRANT','Role já possui SELECT na view');
END

/* ============================
   8 - DENY DML
============================ */

SET @SQL = N'DENY INSERT, UPDATE, DELETE TO [' + @RoleName + N'];';
EXEC sp_executesql @SQL;

INSERT INTO @Log VALUES (GETDATE(),'DENY','INSERT, UPDATE, DELETE negados');

/* ============================
   9 - TESTE
============================ */

BEGIN TRY
    SET @SQL = N'
    EXECUTE AS LOGIN = ' + QUOTENAME(@UserTest,'''') + N';
    SELECT TOP 1 * 
    FROM [' + @SchemaNameProp + N'].[' + @ObjectName + N'];
    REVERT;';

    EXEC sp_executesql @SQL;

    INSERT INTO @Log VALUES (GETDATE(),'TESTE','Teste executado com sucesso para ' + @UserTest);
END TRY
BEGIN CATCH
    INSERT INTO @Log VALUES (GETDATE(),'TESTE','Erro: ' + ERROR_MESSAGE());
END CATCH

/* ============================
   RESULTADO FINAL
============================ */

SELECT 
    @LoginExecutor AS LoginExecutor,
    *
FROM @Log
ORDER BY DataExecucao;