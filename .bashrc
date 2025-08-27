# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# don't put duplicate lines or lines starting with space in the history.
# See bash(1) for more options
HISTCONTROL=ignoreboth

# append to the history file, don't overwrite it
shopt -s histappend

# for setting history length see HISTSIZE and HISTFILESIZE in bash(1)
HISTSIZE=1000
HISTFILESIZE=2000

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# If set, the pattern "**" used in a pathname expansion context will
# match all files and zero or more directories and subdirectories.
#shopt -s globstar

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

# set a fancy prompt (non-color, unless we know we "want" color)
case "$TERM" in
    xterm-color|*-256color) color_prompt=yes;;
esac

# uncomment for a colored prompt, if the terminal has the capability; turned
# off by default to not distract the user: the focus in a terminal window
# should be on the output of commands, not on the prompt
#force_color_prompt=yes

if [ -n "$force_color_prompt" ]; then
    if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
	# We have color support; assume it's compliant with Ecma-48
	# (ISO/IEC-6429). (Lack of such support is extremely rare, and such
	# a case would tend to support setf rather than setaf.)
	color_prompt=yes
    else
	color_prompt=
    fi
fi

if [ "$color_prompt" = yes ]; then
    PS1='${debian_chroot:+($debian_chroot)}\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
else
    PS1='${debian_chroot:+($debian_chroot)}\u@\h:\w\$ '
fi
unset color_prompt force_color_prompt

# If this is an xterm set the title to user@host:dir
case "$TERM" in
xterm*|rxvt*)
    PS1="\[\e]0;${debian_chroot:+($debian_chroot)}\u@\h: \w\a\]$PS1"
    ;;
*)
    ;;
esac

# enable color support of ls and also add handy aliases
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    #alias dir='dir --color=auto'
    #alias vdir='vdir --color=auto'

    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

# colored GCC warnings and errors
#export GCC_COLORS='error=01;31:warning=01;35:note=01;36:caret=01;32:locus=01:quote=01'

# some more ls aliases
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# Add an "alert" alias for long running commands.  Use like so:
#   sleep 10; alert
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'

# Alias definitions.
# You may want to put all your additions into a separate file like
# ~/.bash_aliases, instead of adding them here directly.
# See /usr/share/doc/bash-doc/examples in the bash-doc package.

if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# enable programmable completion features (you don't need to enable
# this, if it's already enabled in /etc/bash.bashrc and /etc/profile
# sources /etc/bash.bashrc).
if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi

## Docker exec helper
# Quickly exec into the latest running moore-agent__latest container
exec_latest_moore_agent() {
    # show all containers
    # docker ps -a

    # find the most recently created running container for images matching moore-agent__latest
    local cid
    cid=$(
        docker ps \
            --filter status=running \
            --format '{{.CreatedAt}}\t{{.ID}}\t{{.Image}}' \
        | grep 'moore-agent__latest' \
        | sort -r \
        | head -n1 \
        | awk '{print $5}'
    )

    # if we got an ID, exec into it; otherwise complain
    if [[ -n "$cid" ]]; then
        docker exec -it "$cid" bash
    else
        echo "No running container found for image starting with moore-agent__latest"
        return 1
    fi
}

# easy alias
alias mount=exec_latest_moore_agent
alias drm='docker rm -f $(docker ps -q)'

# pull [remote] — pulls from the given remote (or “origin” if none specified) on the current branch
pull() {
  # use the first arg as remote, or default to “origin”
  local remote=${1:-origin}

  # find the current branch name
  local branch
  branch=$(git rev-parse --abbrev-ref HEAD)

  echo "> git pull $remote $branch"
  echo " "

  git submodule foreach --recursive "
    echo
    echo '⤷ entering submodule: ' \$path

    sub_branch=$(git rev-parse --abbrev-ref HEAD)
    echo ' * branch           ' \$sub_branch

    git pull $remote $sub_branch -X ours
  "

  echo
  echo "-> Back to main"

  # run the pull
  git pull "$remote" "$branch" -X ours
}
push() {
  # use the first arg as remote, or default to “origin”
  local remote=${1:-origin}

  local branch
  branch=$(git rev-parse --abbrev-ref HEAD)

  git submodule foreach --recursive bash -c '
    echo
    echo "⤷ entering submodule: $path"

    # detect the current branch of the submodule
    sub_branch=$(git rev-parse --abbrev-ref HEAD)
    echo " * branch           $sub_branch"

    git push -u origin "$sub_branch"
  ' _ "$message"
  if [ $? -ne 0 ]; then
    return 1
  fi

  echo "> git push -u $remote $branch"
  git push -u "$remote" "$branch"
}
fetch() {
  git submodule foreach --recursive "git fetch --all"

  echo "-> Back to main"
  git fetch --all

  echo "Done."
}
prune() {
    git fetch --prune
    git remote prune origin
    # git branch --merged main \
    # | egrep -v '(^\*| main| develop)' \
    # | xargs -r git branch -d
}
# Usage: new [<branch-name>]
#        new 167-branch-name
new() {
    # default branch suffix if none provided
    local suffix="${1:-new-branch}"
    # compose your feature‑branch name
    local newbranch="alex.navarro-${suffix}"

    # --- top‑level repo ---
    git fetch --all
    git checkout main
    git pull origin main
    git checkout -b "${newbranch}"

    # make sure all submodules are initialized
    git submodule update --init --recursive

    # --- each submodule, recursively ---
    git submodule foreach --recursive "
        echo
        echo '⤷ entering submodule: ' \$path
        git fetch --all
        git checkout main
        git pull   origin main
        git checkout -b '${newbranch}'
    "
}
# Usage: reup [<branch>]
#   reup            # defaults to main
#   reup develop    # merge from origin/develop instead
reup() {
  # the branch you want to re‑merge in
  local reupBranch="${1:-main}"

  # detect whatever branch you’re currently on
  local current=$(git rev-parse --abbrev-ref HEAD)

  # --- top‑level repo ---
  git fetch --all
  git pull  origin "$current" -X ours
  git merge origin/"$reupBranch" \
    --strategy-option=ours        \
    --no-ff                       \
    --no-edit

  # make sure all submodules are checked out
  git submodule update --init --recursive

  # --- each submodule, same steps ---
  git submodule foreach --recursive "
    echo
    echo \"⤷ entering submodule: \$path\"

    git fetch --all
    git pull  origin '$current' -X ours
    git merge origin/'$reupBranch' \
      --strategy-option=ours       \
      --no-ff                      \
      --no-edit

    git push origin '$current'
  "

  # finally, push the top‑level repo (and any moved submodule refs)
  git push --recurse-submodules=on-demand origin "$current"
}
# Usage: commit [<message>]
#   commit "my commit message"
commit() {
  local message="${1:-updates}"
  # detect whatever branch you’re currently on in the superproject
  local current
  current=$(git rev-parse --abbrev-ref HEAD)

  git fetch --all

  git submodule foreach --recursive bash -c '
    echo
    echo "⤷ entering submodule: $path"

    # detect the submodule’s own current branch
    sub_branch=$(git rev-parse --abbrev-ref HEAD)
    echo " * branch           $sub_branch"

    # check for any changes (staged, unstaged, untracked)
    if [ -n "$(git status --porcelain)" ]; then
      echo "   • changes detected, committing…"
      git add .
      git commit -m "$1"
      git push -u origin "$sub_branch"
    else
      echo "   • no changes, skipping commit/push"
    fi
  ' _ "$message"

  echo
  echo "-> Back to main"

  # finally, back in the superproject, commit & push if needed
  if [ -n "$(git status --porcelain)" ]; then
    git add .
    git commit -m "$message"
    git push -u origin "$current"
  else
    echo "Superproject: no changes to commit"
  fi
}

status() {
  # ANSI color codes
  local GREEN='\033[0;32m'
  local RED='\033[0;31m'
  local RESET='\033[0m'

  git submodule foreach --recursive "
    local_branch=\$(git rev-parse --abbrev-ref HEAD)
    # no changes?
    if [ -z \"\$(git status --porcelain)\" ]; then
      # grab the branch line, strip leading '## '
      branch_line=\$(git status --porcelain -b | head -n1 | sed 's/^## //')
      # if ahead or behind, warn in red
      if echo \"\$branch_line\" | grep -qE 'ahead|behind'; then
        printf \"%b\n\" \"${RED}\$branch_line${RESET}\"
      else
        # perfectly clean & in sync
        printf \"%b\n\" \"${GREEN}Nothing to commit, working tree clean${RESET}\"
      fi
    else
      # show full status if there are changes
      git status
    fi
    printf \" * on branch %s\n\" \"\$local_branch\"
  "

  echo
  echo "Entering 'root'"

  if [ -z "$(git status --porcelain)" ]; then
    branch_line=$(git status --porcelain -b | head -n1 | sed 's/^## //')
    if echo "$branch_line" | grep -qE 'ahead|behind'; then
      printf "%b\n" "${RED}$branch_line${RESET}"
    else
      printf "%b\n" "${GREEN}Nothing to commit, working tree clean${RESET}"
    fi
  else
    git status
  fi

  echo " * on branch $(git rev-parse --abbrev-ref HEAD)"
}

# usage: main
main() {
  git submodule foreach --recursive "
    echo
    echo '⤷ entering submodule: ' \$path
    git checkout main
  "

  git checkout main

  pull
}

# Usage: squash <target-branch>
squash() {
  if [ -z "$1" ]; then
    echo "Usage: squash <target-branch>"
    return 1
  fi

  local current
  current=$(git rev-parse --abbrev-ref HEAD)

  git fetch --all

  git submodule foreach --recursive bash -c '
    echo
    echo "⤷ entering submodule: $path"

    sub_branch=$(git rev-parse --abbrev-ref HEAD)
    echo " * branch           $sub_branch"

    git merge --squash -X ours "$1"

    git add .
    git commit -am "Merged branch '$1' (Squashed)"
    git push -u origin "$sub_branch"
  ' _ "$message"
  if [ $? -ne 0 ]; then
    return 1
  fi

  echo
  echo "-> Back to main"

  git merge --squash -X ours "$1"
  if [ $? -ne 0 ]; then
    echo "Merge failed in the superproject, aborting squash"
    return 1
  fi

  git add .
  git commit -am "Merged branch '$1' (Squashed)"
  git push -u origin "$current"
}

# Usage: checkout <branch-name>
checkout() {
  if [ -z "$1" ]; then
    echo "Usage: checkout <branch-name>"
    return 1
  fi

  local branch_name="$1"
  git submodule foreach --recursive "
    echo
    echo '⤷ entering submodule: ' \$path

    # checkout the specified branch in each submodule
    git checkout '$branch_name'
  "

  echo
  echo "-> Back to main"

  # checkout the specified branch in the superproject
  git checkout "$branch_name"
}

# Usage: retag <tag-name> <branch-name>
# Will re-up the tag to the current commit
retag() {
  git fetch --all
  pull

  local tag_name="${1}"
  if [ -z "$tag_name" ]; then
    echo "Usage: retag <tag-name>"
    return 1
  fi

  local branch_name="${2:-main}"  # default to 'main' if no branch specified
  git tag -f "$tag_name" "$branch_name"
  git push --force origin "$tag_name"
}

releaseNotes() {
  local repo="${1}"
  if [ -z "$repo" ]; then
    echo "Usage: releaseNotes <repo>"
    return 1
  fi

  ( cd scripts && yarn tsx get-release-notes.ts -r "$repo" ) || {
    echo "Failed to generate release notes for $repo"
    return 1
  }
}

searchDel() {
  if [ -z "$1" ]; then
    echo "Usage: searchDel <filename>"
    return 1
  fi
  echo "Searching for files named '$1' and deleting them..."
  find . -type f -name $1 -delete
  echo "Done."
}

# Kill any process listening on a given TCP port (defaults to 2024)
# Usage: killport [port]
killport() {
    # use first arg or default to 2024
    local port="${1:-2024}"
    # find PIDs listening on the port
    local pids
    pids=$(lsof -tiTCP:"$port" -sTCP:LISTEN -Pn)
    if [ -z "$pids" ]; then
        echo "No process listening on port $port"
        return 1
    fi

    # attempt a graceful shutdown
    echo "Killing processes on port $port: $pids"
    kill $pids

    # give them a moment
    sleep 2

    # see if any remain
    pids=$(lsof -tiTCP:"$port" -sTCP:LISTEN -Pn)
    if [ -n "$pids" ]; then
        # force‑kill any stragglers
        echo "Still running on port $port: $pids – forcing kill"
        kill -9 $pids
    fi

    echo "Port $port is now free"
}

export PATH="/home/alex-navarro/bin:$PATH"

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
__conda_setup="$('/home/alex-navarro/anaconda3/bin/conda' 'shell.bash' 'hook' 2> /dev/null)"
if [ $? -eq 0 ]; then
    eval "$__conda_setup"
else
    if [ -f "/home/alex-navarro/anaconda3/etc/profile.d/conda.sh" ]; then
        . "/home/alex-navarro/anaconda3/etc/profile.d/conda.sh"
    else
        export PATH="/home/alex-navarro/anaconda3/bin:$PATH"
    fi
fi
unset __conda_setup
# <<< conda initialize <<<

alias activate='conda activate mooreplatformbe'
alias sandbox='sudo chown root chrome-sandbox && sudo chmod 4755 chrome-sandbox'
alias gti='git'

disable_kvm() {
  sudo rmmod kvm_intel kvm
}

# Default Conda environment
# conda deactivate
# conda activate moore_agent_host

# VCS
export LM_LICENSE_FILE=27020@192.168.56.61
export VCS_ARCH_OVERRIDE=linux
export VCS_HOME=/usr/synopsys/vcs/W-2024.09
export LD_LIBRARY_PATH=/usr/lib/x86_64-linux-gnu:$VCS_HOME/linux/lib
export PATH=$PATH:$VCS_HOME/linux/bin

# Editor
export EDITOR=code
export FORCE_COLOR=1

# Mooreslab
export MOORESLABAI_BACKEND_DIR="$HOME/github/mooreplatformbe/mooreCube"

# alias vcs='vcs -full64'
# alias vcs='bash /usr/synopsys/vcs/W-2024.09/linux/bin/vcs -full64'

# Starship.rs
eval "$(starship init bash)"

export PATH="$HOME/.yarn/bin:$HOME/.config/yarn/global/node_modules/.bin:$PATH"

# ########################### #
#         GOOGLE CLOUD        #
# ########################### #

# The next line updates PATH for the Google Cloud SDK.
if [ -f '/home/alex-navarro/Downloads/google-cloud-cli-linux-x86_64/google-cloud-sdk/path.bash.inc' ]; then . '/home/alex-navarro/Downloads/google-cloud-cli-linux-x86_64/google-cloud-sdk/path.bash.inc'; fi

# The next line enables shell command completion for gcloud.
if [ -f '/home/alex-navarro/Downloads/google-cloud-cli-linux-x86_64/google-cloud-sdk/completion.bash.inc' ]; then . '/home/alex-navarro/Downloads/google-cloud-cli-linux-x86_64/google-cloud-sdk/completion.bash.inc'; fi

# gcloud config set project summer-presence-424622-b2

# Usage: mcloud
# Usage: mcloud <command> <args>
# Usage: mcloud <command> <command2> <args>
mcloud() {
  command="${1:-ssh}"
  command2="${2}"
  shift  # remove the first argument

  # If command2 is provided, shift again to remove it
  if [ -n "$command2" ]; then
    shift
  fi

  if [ -n "$command2" ]; then
    echo ">> gcloud compute $command $command2 mooreslabai --zone us-central1-b --project summer-presence-424622-b2 $@"
    gcloud compute "$command" "$command2" mooreslabai \
      --zone "us-central1-b" \
      --project "summer-presence-424622-b2" \
      "$@"
  else
    echo ">> gcloud compute $command mooreslabai --zone us-central1-b --project summer-presence-424622-b2 $@"
    gcloud compute "$command" mooreslabai \
      --zone "us-central1-b" \
      --project "summer-presence-424622-b2" \
      "$@"
  fi
}

gccrestart() {
  gcloud compute instances stop  mooreslabai --zone us-central1-b
  gcloud compute instances start mooreslabai --zone us-central1-b
}

gccsftp() {
  gcloud compute ssh --zone "us-central1-b" "sftp-server" --project "summer-presence-424622-b2"
}

gcrhel() {
  command="${1:-ssh}"
  command2="${2}"
  shift  # remove the first argument

  # If command2 is provided, shift again to remove it
  if [ -n "$command2" ]; then
    shift
  fi

  if [ -n "$command2" ]; then
    echo ">> gcloud compute $command $command2 rhel8 --zone us-central1-b --project summer-presence-424622-b2 $@"
    gcloud compute "$command" "$command2" rhel8 \
      --zone "us-central1-b" \
      --project "summer-presence-424622-b2" \
      "$@"
  else
    echo ">> gcloud compute $command rhel8 --zone us-central1-b --project summer-presence-424622-b2 $@"
    gcloud compute "$command" rhel8 \
      --zone "us-central1-b" \
      --project "summer-presence-424622-b2" \
      "$@"
  fi
}

help() {
  echo " "
  echo "/---------------- Git ----------------/"
  echo "pull <remote = origin> - Pulls all from current branch (including submodules)"
  echo "push - Pushes all (including submodules)"
  echo "fetch <remote = origin> - Fetches all (including submodules)"
  echo "prune - Prunes all local git branches that aren't on the remote anymore"
  echo "new <branch-name> - Creates a new branch prefix with 'alex.navarro' (including for submodules)"
  echo "reup <branch> - Merges 'origin/main -X ours' (including submodules)"
  echo "commit <message> - Commits and pushes (including submodules)"
  echo "status - Echos a super git status for all (including submodules)"
  echo "main - Checks out the origin/main branch, pulls the latest (including submodules)"
  echo "squash <target-branch> - Will squash & merge (with -X ours) on target branch"
  echo "checkout - Will checkout a given branch (including submodules)"
  echo "retag <tag> - Forcibly change a github tag to your current commit"
  echo "releaseNotes <repo name> - Generates release notes for a given repo name in mooreslabaiv1"
  echo "searchDel <filename> - Searches for all files given a filename or glob, and deletes them"
  echo "killport <port> - Forcibly kills any process running on the given port"
  echo " "
  echo "/---------------- Misc ----------------/"
  echo "disable_kvm - Disables KVM by removing the kvm_intel and kvm modules"
  echo "/---------------- Google Cloud ----------------/"
  echo "mcloud <command = ssh> <command2> <args> - SSH or command into the moorselabai debian VM"
  echo "gccrestart - Restart the mooreslabai debian VM"
  echo "gccsftp - SSH into the SFTP VM"
  echo "gcrhel <command = ssh> <command2> <args> - SSH or command into the RHEL8 VM"
  echo " "
}
