// Copyright © 2025 MooreslabAI

import type { SpawnOptions } from 'child_process'

// Core
import { spawn } from 'child_process'
import EventEmitter from 'events'
import chalk from 'chalk'

// Node.js
import { singleThreadedInterval } from './singleThreadedInterval'
import { resolve } from 'path'

type CustomOptions = {
  killSignal?: string
  args?: string[]
}

type EventMap = {
  close: [ChildProcess]
  stdout: [string]
  stderr: [string]
  stdany: [string]
}

export const ANSI_ESCAPE = /\x1b\[[0-9;]*m/g

// This is a wrapper around the Node.js child_process module.
// It provides a more convenient interface for spawning child processes,
// handling their output, and waiting for specific text or conditions.
// It also handles signals like SIGINT and SIGTERM to gracefully terminate the child process.
// It emits events for stdout, stderr, and close events.
export class ChildProcess extends EventEmitter<EventMap> {
  // Instructions
  public readonly command: string
  public readonly args: string[]
  public readonly options: SpawnOptions
  public readonly fullCommand: string
  public killSignal: NodeJS.Signals = 'SIGINT'

  // State
  public child: ReturnType<typeof spawn> | null = null

  // Output
  public exitCode: number | null = null
  public out: string[] = []
  public err: string[] = []
  public all: string[] = []

  constructor(
    command: string,
    options: SpawnOptions & CustomOptions = {}
  ) {
    super()

    const {
      killSignal = 'SIGINT',
      args = [],
      ...spawnOptions
    } = options

    if (options.cwd && typeof options.cwd === 'string') {
      options.cwd = resolve(options.cwd)
    }

    if (!options.stdio) {
      // stdio options are based on:
      // [ stdin, stdout, stderr ]
      // This will ignore all stdin
      // This will pipe stdout and stderr to the parent process
      options.stdio = ['inherit', 'pipe', 'pipe']
    }

    this.command = command
    this.fullCommand = `${command} ${args.join(' ')}`.trim()
    this.killSignal = killSignal
    this.args = args
    this.options = spawnOptions

    childProcesses.push(this)

    this.execute()
  }

  // //////////////////////// //
  //      Private Methods     //
  // //////////////////////// //

  private execute() {
    console.debug('Starting child process with command: '
      + `${chalk.cyan(this.command)} ${chalk.magenta(this.args.join(' '))}`)

    const child = spawn(
      this.command,
      this.args,
      this.options
    )

    // Subscribe to the piped child data output
    child.stdout.setEncoding('utf8')
    child.stderr.setEncoding('utf8')
    child.stdout.on('data', (data: string) => this.onStdout(data))
    child.stderr.on('data', (data: string) => this.onStderr(data))

    const terminateCallback = this.onParentProcessTerminated.bind(this)

    // Listen into SIGINT from the parent process
    process.on('SIGINT', terminateCallback)
    process.on('SIGTERM', terminateCallback)

    // Listen to any "failed to spawn" errors
    child.on('error', (error) => {
      process.off('SIGINT', terminateCallback)
      process.off('SIGTERM', terminateCallback)
      console.log(error)
      this.onStderr(error.message)
      this.exitCode = 1
      this.emit('close', this)
    })

    // Listen to when the child process exits
    child.on('close', (code) => {
      process.off('SIGINT', terminateCallback)
      process.off('SIGTERM', terminateCallback)
      this.exitCode = code ?? child.exitCode ?? 0
      this.emit('close', this)
    })

    this.child = child
  }

  private onParentProcessTerminated() {
    console.log('Kill signal received, terminating child process', this.fullCommand)
    if (this.isRunning()) {
      this.child.kill('SIGTERM')
    }
  }

  private format(input: string): string {
    // Regular expression to match ANSI escape sequences for colors
    // Replace all matches with empty string
    return input.replace(ANSI_ESCAPE, '')
  }

  private onStdout(chunk: string) {
    chunk = this.format(chunk)
    this.out.push(chunk)
    this.all.push(chunk)
    this.emit('stdout', chunk)
    this.emit('stdany', chunk)
  }

  private onStderr(chunk: string) {
    chunk = this.format(chunk)
    this.err.push(chunk)
    this.all.push(chunk)
    this.emit('stderr', chunk)
    this.emit('stdany', chunk)
  }

  // //////////////////////// //
  //      Public Methods      //
  // //////////////////////// //

  public isRunning(): boolean {
    return this.child && this.exitCode === null
  }

  public halt(): boolean {
    if (this.isRunning()) {
      this.child.kill(this.killSignal)
      return true
    }
    return false
  }

  public getStdout(): string {
    return this.out.join('')
  }

  public getStderr(): string {
    return this.err.join('')
  }

  public getAllOutput(): string {
    return this.all.join('')
  }

  // Deferred promises!
  public async waitForText(partial: string, timeoutMs: number = 60_000): Promise<this> {
    return new Promise((accept, reject) => {
      // Timeout handling!
      let timer: ReturnType<typeof setTimeout>
      if (timeoutMs > 0) {
        timer = setTimeout(() => {
          reject(
            new TimeoutError(
              `Timeout waiting for text: "${partial}" in command: ${this.fullCommand}`,
              timeoutMs
            )
          )
        }, timeoutMs)
      }

      // Listener handling!
      let listener = (data: string) => {
        if (data.includes(partial)) {
          this.off('stdout', listener)
          clearTimeout(timer)
          accept(this)
        }
      }

      listener = listener.bind(this)

      // Child closing handling!
      this.once('close', () => {
        clearTimeout(timer)
        this.off('stdout', listener)
        reject(
          new Error(`Child process closed before text was found: "${partial}"`)
        )
      })

      this.on('stdout', listener)
    })
  }

  public async waitForPoll(
    pollFn: () => Promise<boolean>,
    pollInterval: null | number = 250,
    timeoutMs: number = 60_000
  ): Promise<this> {
    return new Promise((accept, reject) => {
      let handled = false

      // Timeout handling!
      let timer: ReturnType<typeof setTimeout>
      if (timeoutMs > 0) {
        timer = setTimeout(() => {
          handled = true
          reject(
            new TimeoutError(
              `Timeout waiting for poll function in command: ${this.fullCommand}`,
              timeoutMs
            )
          )
        }, timeoutMs)
      }

      // Polling loop
      const interval = singleThreadedInterval(async () => {
        let result = false
        try {
          result = await pollFn()
        }
        catch {
          result = false
        }

        if (result) {
          handled = true
          clearInterval(interval)
          clearTimeout(timer)
          accept(this)
        }
      }, pollInterval)

      // Child closing handling!
      this.once('close', () => {
        if (handled) {
          return
        }
        clearInterval(interval)
        clearTimeout(timer)
        reject(
          new Error('Child process closed before poll function returned true')
        )
      })
    })
  }

  public async waitForExit(timeoutMs: number = 60_000): Promise<this> {
    return new Promise((accept, reject) => {
      // Timeout handling!
      let timer: ReturnType<typeof setTimeout>
      if (timeoutMs && timeoutMs > 0) {
        timer = setTimeout(() => {
          reject(
            new TimeoutError(
              `Timeout waiting for child process to exit: ${this.fullCommand}`,
              timeoutMs
            )
          )
        }, timeoutMs)
      }

      // Child closing handling!
      this.once('close', () => {
        clearTimeout(timer)
        accept(this)
      })
    })
  }
}

export class TimeoutError extends Error {
  readonly timeout: number
  constructor(message: string, timeout: number) {
    super(message)
    this.name = 'TimeoutError'
    this.timeout = timeout
  }
}

// Graceful shutdown handling:
const childProcesses: ChildProcess[] = []
export function quitAllChildProcesses() {
  if (!childProcesses.length) {
    return
  }

  for (const childProcess of childProcesses) {
    if (childProcess.isRunning()) {
      console.info('Quitting child process:', childProcess.fullCommand)
      childProcess.halt()
    }
  }
}
