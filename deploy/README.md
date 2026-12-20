# MiniMac — publicação estática

O runtime é o Nginx central existente em `/opt/docker-stack/proxy/nginx/docker-compose.yml`. A imagem GHCR é usada apenas para extrair o site estático validado. O CI não acessa mais o Raspberry Pi e não realiza deploy remoto automático. Os arquivos `docker-stack*.yml` são legados e não devem ser usados no MiniMac.

| Ambiente | Branch | Checkout | Domínio |
| --- | --- | --- | --- |
| DEV | dev | /opt/projects/website-portfolio-dev | dev.phasscode.com |
| PROD | master | /opt/projects/website-portfolio | phasscode.com |

1. Confirmar que o proxy central inclui `/opt/projects/*/nginx.conf` e monta `/opt/projects` de forma legível; confirmar permissões para criar o lock e escrever no checkout. Confirmar que o hostname ainda não está duplicado em outro include.
2. Clonar a branch revisada no checkout indicado (não reutilizar um checkout de outro projeto), ou atualizar com fast-forward. Manter checkout limpo. A homologação DEV precede PROD.
3. Aguardar os jobs de CI/smoke/release. Copiar o digest e o SHA do resumo da execução; não utilizar uma tag mutável. Se o GHCR for privado, configurar login somente leitura previamente no host.
4. No checkout correto, executar primeiro o plano, sem alterações:

```bash
bash deploy/minimac-deploy.sh development ghcr.io/sladesouzasantos/website-portfolio@sha256:DIGEST GIT_SHA
```

Substituir DIGEST e GIT_SHA pelos valores completos. Quando verificado, repetir com `--apply`. Para PROD substituir `development` por `production` após a homologação e usar o digest/SHA publicados da branch PROD.

O script prepara uma release isolada, confere a revisão da imagem, ativa o symlink `dist`, instala `nginx.conf` local se ausente, valida e recarrega o proxy e confere o HTML servido localmente. Em erro, restaura a release anterior e remove a configuração criada nesta tentativa. Não apaga releases antigas, volumes nem arquivos de outros projetos. Configuração já existente que diverge deve ser revisada manualmente. Antes de publicar, verificar novamente `nginx -t` e o domínio local com cabeçalho Host. O operador configura a rota Cloudflare para o Nginx central e testa publicamente após validar DEV.
