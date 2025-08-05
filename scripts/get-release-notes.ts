// Copyright © 2025 MooreslabAI
// #!/usr/bin/env tsx

import yargs from 'yargs'
import { hideBin } from 'yargs/helpers'

// Import Node utilities for spawning commands
import { exec } from 'child_process'
import { promisify } from 'util'

// If you're not logged in, download the GH CLI and run `gh auth login` first!
// You can run this script with `npm run get-release-notes`

const args = yargs(hideBin(process.argv))
  .usage('Usage: $0')
  .option('repo', {
    alias: 'r',
    type: 'string',
    description: 'mooreslabaiv1 GitHub repository in the format "repo" defaults to your current repository',
    default: ''
  })
  .help()
  .argv

// Wrap exec in a promise
const execAsync = promisify(exec)

async function main(): Promise<void> {
  const parsedArgs = await args
  const repoSSHUrl: string = parsedArgs.repo
    ? parsedArgs.repo.startsWith('git@')
      ? parsedArgs.repo
      : `git@github.com:mooreslabaiv1/${parsedArgs.repo}`
    : await getCurrentRemote()

  // Extract "owner" and "repo" from the SSH URL
  const match: RegExpMatchArray | null = repoSSHUrl.match(
    /github\.com[:/]+([^/]+)\/([^/]+)(?:\.git)?$/
  )
  if (!match) {
    console.error(`Error: could not parse owner/repo from ${repoSSHUrl}`)
    process.exit(1)
  }
  const owner: string = match[1]
  const repo: string = match[2]

  try {
    // Use the GitHub CLI to list all PRs (open, closed, merged)
    //   --state all       → include every state
    //   --json number,body→ return only PR number and body
    //   --limit 1000      → fetch up to 1000 PRs in one shot
    const cmd: string = `gh pr list --repo ${owner}/${repo} --state all --json number,body --limit 1000`
    const { stdout, stderr } = await execAsync(cmd)

    if (stderr) {
      console.error(`gh CLI error: ${stderr}`)
      process.exit(1)
    }

    // Parse the JSON array of PRs
    const prs: { number: number; body: string }[] = JSON.parse(stdout)

    // Print each PR’s number and description (or a placeholder)
    for (const pr of prs) {
      let releaseNote: string = 'No release note'

      // Grab all lines after the "## Release note one-line description" header and before the next "##" header
      if (pr.body && pr.body.includes('## Release note one-line description')) {
        let bodyCropped = pr.body.split('## Release note one-line description')[1]
        bodyCropped = bodyCropped.split('##')[0]
        releaseNote = bodyCropped.trim()
      }
      console.log(`PR #${pr.number}: ${releaseNote}`)
    }
  }
  catch (err) {
    console.error('Failed to fetch PR descriptions:', err)
    process.exit(1)
  }
}

async function getCurrentRemote(): Promise<string> {
  try {
    const { stdout } = await execAsync('git remote get-url origin')
    return stdout.trim()
  } catch (err) {
    console.error('Failed to get current remote:', err)
    process.exit(1)
  }
}

main()
