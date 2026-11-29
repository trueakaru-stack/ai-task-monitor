function Get-CompletedSourceWorkerErrorTypes {
 param([Parameter(Mandatory=$true)]$Worker,[Parameter(Mandatory=$true)]$Async)
 # Enumerating a live PSDataCollection waits for it to close. The worker may
 # itself be waiting for the test to close its mailbox, so never enumerate it
 # until the asynchronous invocation has finished.
 if(-not $Async.IsCompleted){return 'worker-running'}
 return (@($Worker.Streams.Error | ForEach-Object {$_.Exception.GetType().Name}) -join ',')
}
