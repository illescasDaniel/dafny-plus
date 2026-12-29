(async () => postMessage((await (await fetch("/echo?worker")).json()).query))().catch(error => postMessage(String(error)));
