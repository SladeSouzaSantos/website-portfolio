# Website Portfolio 🚀

![CI / Release Status](https://github.com/SladeSouzaSantos/website-portfolio/actions/workflows/deploy.yml/badge.svg)

Portfólio profissional clássico, separado do portfólio novo em gbc.phasscode.com.

## Engenharia e infraestrutura

- CI: lint HTML/CSS/JS e smoke HTTP da imagem AMD64.
- Release: imagens GHCR multi-arquitetura (AMD64/ARM64), tags `dev`, `prod` e SHA, e digest imutável.
- Deploy: aplicação supervisionada no MiniMac, Nginx central e diretórios em `/opt/projects/`, sem Docker Swarm nem deploy remoto automático.
- DEV: `dev.phasscode.com` (`dev`); PROD: `phasscode.com` e `www.phasscode.com` (`master`).

Consulte o [runbook de implantação do MiniMac](deploy/README.md). O deploy do Raspberry Pi e suas stacks ficam como configuração histórica.
