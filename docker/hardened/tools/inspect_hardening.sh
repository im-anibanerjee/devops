# print the hardening settings docker stored for one container
c=$1
docker inspect "$c" --format 'user              {{.Config.User}}
read-only root    {{.HostConfig.ReadonlyRootfs}}
tmpfs             {{.HostConfig.Tmpfs}}
cap_drop          {{.HostConfig.CapDrop}}
cap_add           {{.HostConfig.CapAdd}}
security_opt      {{.HostConfig.SecurityOpt}}
memory            {{.HostConfig.Memory}} bytes (swap {{.HostConfig.MemorySwap}})
cpus (nano)       {{.HostConfig.NanoCpus}}
pids limit        {{.HostConfig.PidsLimit}}
init              {{.HostConfig.Init}}
restart policy    {{.HostConfig.RestartPolicy.Name}}
log driver        {{.HostConfig.LogConfig.Type}} {{.HostConfig.LogConfig.Config}}
stop timeout      {{.Config.StopTimeout}}
health            {{.State.Health.Status}}'
