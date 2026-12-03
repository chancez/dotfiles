# Shared by the ec2:* mise tasks. Sourced, not executed.
#
# Account-specific settings live in $EC2_STATE_DIR/terraform.tfvars, next to the state, because
# this repo is public and worktrees come and go. See infra/ec2/terraform.tfvars.example.

set -euo pipefail

EC2_MODULE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EC2_STATE_DIR="${EC2_STATE_DIR:-$HOME/.local/state/dotfiles-ec2}"
EC2_TFVARS="$EC2_STATE_DIR/terraform.tfvars"
EC2_SSH_CONFIG="$EC2_STATE_DIR/ssh_config"
export TF_DATA_DIR="$EC2_STATE_DIR/.terraform"
# git push in ec2:bootstrap goes through the same config.
export GIT_SSH_COMMAND="ssh -F $EC2_SSH_CONFIG"

tf() {
  terraform -chdir="$EC2_MODULE_DIR" "$@"
}

tf_init() {
  if [[ ! -f "$EC2_TFVARS" ]]; then
    echo "missing $EC2_TFVARS; start from $EC2_MODULE_DIR/terraform.tfvars.example" >&2
    exit 1
  fi
  tf init -input=false -upgrade=false -backend-config="path=$EC2_STATE_DIR/terraform.tfstate" >/dev/null
}

# Reads a terraform output; fails if nothing has been applied yet.
out() {
  tf output -raw "$1"
}

ec2() {
  aws --profile "$(out aws_profile)" --region "$(out region)" ec2 "$@"
}

instance_state() {
  ec2 describe-instances --instance-ids "$(out instance_id)" \
    --query 'Reservations[0].Instances[0].State.Name' --output text
}

# ssh reaches the instance through an AWS tunnel (SSM or an Instance Connect Endpoint), so the
# host alias needs no address or open port, only the instance id. Host keys go to their own file
# because a rebuilt instance gets new ones.
write_ssh_config() {
  local name profile region proxy
  name="$(out name)"
  profile="$(out aws_profile)"
  region="$(out region)"
  case "$(out access)" in
    ssm) proxy="ssm start-session --target %h --document-name AWS-StartSSHSession --parameters portNumber=%p" ;;
    eice) proxy="ec2-instance-connect open-tunnel --instance-id %h --remote-port %p" ;;
  esac
  mkdir -p "$HOME/.ssh/config.d"
  cat >"$HOME/.ssh/config.d/$name" <<SSH
# Written by mise run ec2:up; regenerated on every apply.
Host $name
    HostName $(out instance_id)
    User $(out user)
    ForwardAgent yes
    IdentityFile ~/.ssh/personal.pub
    IdentitiesOnly yes
    UserKnownHostsFile $EC2_STATE_DIR/known_hosts
    StrictHostKeyChecking accept-new
    ProxyCommand aws --profile $profile --region $region $proxy
SSH
  # The tasks use this, so they work before ~/.ssh/config gains its Include of config.d.
  printf 'Include %s\nInclude %s\n' "$HOME/.ssh/config.d/$name" "$HOME/.ssh/config" >"$EC2_SSH_CONFIG"
}

ssh() {
  command ssh -F "$EC2_SSH_CONFIG" "$@"
}

scp() {
  command scp -F "$EC2_SSH_CONFIG" "$@"
}

# Installs every .deb in $EC2_STATE_DIR/packages on the host, for packages an account requires
# that cannot live in this public repo (e.g. a security agent and its configuration). One
# apt-get call installs them all, so dependencies between them resolve in either order.
install_packages() {
  local host="$1" debs=()
  shopt -s nullglob
  debs=("$EC2_STATE_DIR"/packages/*.deb)
  shopt -u nullglob
  ((${#debs[@]})) || return 0
  ssh "$host" 'rm -rf ~/packages && mkdir -p ~/packages'
  scp -q "${debs[@]}" "$host:packages/"
  ssh "$host" 'sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ~/packages/*.deb'
}

# Waits until ssh answers, then until first-boot provisioning has finished. The instance reports
# running well before either.
wait_for_ssh() {
  local host="$1"
  for _ in $(seq 60); do
    ssh -o ConnectTimeout=10 -o BatchMode=yes "$host" true 2>/dev/null && break
    sleep 5
  done
  ssh -o BatchMode=yes "$host" 'cloud-init status --wait >/dev/null'
}

# Names the host as a cm remote and a kspaces host, in drop-ins beside the tracked configs, so it is
# listed while it exists and its name stays out of this repo. An empty table means "the ssh alias
# of this name", which write_ssh_config provides.
write_host_configs() {
  local name
  name="$(out name)"
  mkdir -p "$HOME/.config/cm/conf.d" "$HOME/.config/kspaces/conf.d"
  printf '# Written by mise run ec2:up.\n[remote.hosts.%s]\n' "$name" >"$HOME/.config/cm/conf.d/$name.toml"
  printf '# Written by mise run ec2:up.\n[hosts.%s]\n' "$name" >"$HOME/.config/kspaces/conf.d/$name.toml"
}

remove_host_configs() {
  local name="$1"
  rm -f "$HOME/.config/cm/conf.d/$name.toml" "$HOME/.config/kspaces/conf.d/$name.toml"
}
