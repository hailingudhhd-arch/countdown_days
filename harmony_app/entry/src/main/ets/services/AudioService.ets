import { media } from '@kit.MediaKit';
import { common } from '@kit.AbilityKit';

/** Native AVPlayer wrapper for event completion sounds and custom audio files. */
export class AudioService {
  private player: media.AVPlayer | undefined = undefined;

  async playFile(context: common.UIAbilityContext, filePath: string): Promise<void> {
    await this.release();
    const player = await media.createAVPlayer();
    this.player = player;
    player.on('stateChange', (state: string) => {
      if (state === 'initialized') {
        player.prepare();
      } else if (state === 'prepared') {
        player.play();
      }
    });
    player.on('error', () => {
      this.release();
    });
    // Sandbox files use file:// URIs; user-picked resources should first be
    // copied into context.filesDir by the import service.
    player.url = 'file://' + filePath;
  }

  async stop(): Promise<void> {
    if (this.player !== undefined) {
      await this.player.stop();
    }
  }

  async release(): Promise<void> {
    if (this.player !== undefined) {
      const current = this.player;
      this.player = undefined;
      await current.release();
    }
  }
}
