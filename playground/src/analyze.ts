// Install the listener before the Wasm module starts its asynchronous initialization.
self.onmessage = async ({ data }) => {
  try {
    const { check } = await import("@ssssota/recheck");
    self.postMessage(check(data.source, data.flags));
  } catch (error) {
    console.error(error);
    self.postMessage("解析に失敗しました。通信状況とブラウザーの Wasm GC 対応をご確認ください。");
  }
};
