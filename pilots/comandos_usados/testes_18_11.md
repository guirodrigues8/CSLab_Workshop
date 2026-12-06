# Topic 4 — Comandos de teste utilizados

Este ficheiro reúne os comandos correspondentes aos testes documentados para o trabalho *“Rootless Containers and Cgroups v2: Mitigating Privilege Escalation and Resource Exhaustion”*.


## 1. Verificação do ambiente

```bash
lsb_release -a
cat /etc/os-release
uname -r
podman info --debug
sudo docker info
```

## 2. Mapeamento UID/GID

### Podman — mapeamento

```bash
podman unshare cat /proc/self/uid_map
podman unshare cat /proc/self/gid_map
```

### Podman — identidade dentro do container

```bash
podman run --rm topic4-test sh -c '
id
cat /proc/self/uid_map
cat /proc/self/gid_map
'
```

### Docker — identidade dentro do container

```bash
sudo docker run --rm topic4-test sh -c '
id
cat /proc/self/uid_map
cat /proc/self/gid_map
'
```

## 3. Linux Capabilities

### Podman

```bash
podman run --rm topic4-test sh -c '
id
grep "^Cap" /proc/self/status
'
```

### Docker

```bash
sudo docker run --rm topic4-test sh -c '
id
grep "^Cap" /proc/self/status
'
```

## 4. Testes de stress — CPU

### Podman

```bash
podman run --rm topic4-test stress-ng \
  --cpu 2 --timeout 30s --metrics-brief
```

### Docker

```bash
sudo docker run --rm topic4-test stress-ng \
  --cpu 2 --timeout 30s --metrics-brief
```

## 5. Testes de stress — memória

### Podman

```bash
podman run --rm topic4-test stress-ng \
  --vm 1 --vm-bytes 384M --vm-keep --timeout 20s --metrics-brief
```

### Docker

```bash
sudo docker run --rm topic4-test stress-ng \
  --vm 1 --vm-bytes 384M --vm-keep --timeout 20s --metrics-brief
```

Os outputs guardados apresentam zero *bogo operations*. Estes resultados são inconclusivos como medição de desempenho ou prova da aplicação de um limite de memória.

## 6. Testes de criação de processos — PIDs

### Podman

```bash
podman run --rm topic4-test stress-ng \
  --fork 100 --timeout 20s --metrics-brief
```

### Docker

```bash
sudo docker run --rm topic4-test stress-ng \
  --fork 100 --timeout 20s --metrics-brief
```

O resultado guardado do Podman está incompleto e não foi encontrado o ficheiro de resultados do Docker. Não é possível apresentar estes testes como uma comparação concluída.

## 7. Benchmark Sysbench — CPU

### Host (nativo)

```bash
sysbench cpu --cpu-max-prime=20000 --threads=1 --time=10 run
```

### Podman — execução 1

```bash
podman run --rm topic4-test sysbench cpu \
  --cpu-max-prime=20000 --threads=1 --time=10 run
```

### Podman — execução 2

```bash
podman run --rm topic4-test sysbench cpu \
  --cpu-max-prime=20000 --threads=1 --time=10 run
```

### Docker

```bash
sudo docker run --rm topic4-test sysbench cpu \
  --cpu-max-prime=20000 --threads=1 --time=10 run
```

## 8. Benchmark Sysbench — memória

### Host (nativo)

```bash
sysbench memory --memory-block-size=1K --memory-total-size=256M \
  --memory-oper=write --threads=1 run
```

### Podman

```bash
podman run --rm topic4-test sysbench memory \
  --memory-block-size=1K --memory-total-size=256M \
  --memory-oper=write --threads=1 run
```

### Docker

```bash
sudo docker run --rm topic4-test sysbench memory \
  --memory-block-size=1K --memory-total-size=256M \
  --memory-oper=write --threads=1 run
```

## 9. Benchmark Sysbench — sistema de ficheiros

### Podman

```bash
podman run --rm topic4-test sh -c '
sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw \
  --time=20 --threads=1 prepare &&

sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw \
  --time=20 --threads=1 run &&

sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw cleanup
'
```

### Docker

```bash
sudo docker run --rm topic4-test sh -c '
sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw \
  --time=20 --threads=1 prepare &&

sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw \
  --time=20 --threads=1 run &&

sysbench fileio --file-total-size=64M --file-num=128 \
  --file-block-size=512K --file-test-mode=rndrw cleanup
'
```

## 10. Verificação de Cgroups v2

```bash
stat -fc %T /sys/fs/cgroup
cat /sys/fs/cgroup/cgroup.controllers
cat /sys/fs/cgroup/cgroup.subtree_control
mount | grep cgroup
```

## 11. Informação e métricas do sistema

```bash
lscpu
free -h
cat /sys/fs/cgroup/cpu.stat
cat /sys/fs/cgroup/memory.current
cat /sys/fs/cgroup/memory.max
cat /sys/fs/cgroup/pids.current
cat /sys/fs/cgroup/pids.max
```

## 12. Observações metodológicas

- A comparação realizada foi entre Podman rootless e Docker rootful. O motor de containers e o modo de execução variam simultaneamente, pelo que os resultados não isolam o efeito de cada factor.
- Os testes de memória apresentam zero *bogo operations* nos outputs disponíveis.
- Os resultados dos testes de PIDs estão incompletos.
- A leitura de métricas na raiz de `/sys/fs/cgroup` não substitui a recolha de métricas no cgroup específico de cada container.
- Os testes de stress não constituem, por si só, testes de *privilege escalation*.
- Os comandos acima documentam os testes efectuados; não acrescentam testes novos nem transformam resultados incompletos em resultados validados.