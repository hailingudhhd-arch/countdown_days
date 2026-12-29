import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/** SHA-256 over UTF-8 text, lowercase hex, matching Flutter package:crypto. */
export async function sha256Hex(text: string): Promise<string> {
  const md = cryptoFramework.createMd('SHA256');
  const bytes: Uint8Array = new util.TextEncoder().encodeInto(text);
  md.updateSync({ data: bytes });
  const digest = md.digestSync();
  let hex = '';
  for (let index = 0; index < digest.data.length; index++) {
    hex += digest.data[index].toString(16).padStart(2, '0');
  }
  return hex;
}
