/**
 * PlaybackStateManager — manages playback state persistence in localStorage
 * for scrobble catch-up when the browser tab is hidden/inactive.
 */
import { DEBUG, cacheKey } from '../api/subsonic.js';

export class PlaybackStateManager {
    constructor() {
        this.storageKey = cacheKey('playbackState');
        this.scrobbledKey = cacheKey('scrobbled');
    }

    saveState(state) {
        try {
            const saveData = {
                currentTrackId: state.currentTrack?.id,
                currentTrackTitle: state.currentTrack?.title,
                currentTrackDuration: state.currentTrack?.duration,
                position: state.position,
                playing: state.playing,
                timestamp: Date.now()
            };
            localStorage.setItem(this.storageKey, JSON.stringify(saveData));
            if (DEBUG()) console.log('State saved to localStorage:', saveData);
        } catch (e) {
            console.error('Failed to save state:', e);
        }
    }

    loadState() {
        try {
            const stored = localStorage.getItem(this.storageKey);
            if (!stored) return null;
            const data = JSON.parse(stored);
            // Validate timestamp - discard if older than 24 hours
            if (data.timestamp && (Date.now() - data.timestamp) > 86400000) {
                localStorage.removeItem(this.storageKey);
                return null;
            }
            if (DEBUG()) console.log('State loaded from localStorage:', data);
            return data;
        } catch (e) {
            console.error('Failed to load state:', e);
            localStorage.removeItem(this.storageKey);
            return null;
        }
    }

    // The server keeps no play history, so tracks count as played only when they
    // still stand in its queue before the current one and the time that passed
    // is what playing them in full takes. A pause or a skip breaks the match.
    calculateMissedTracks(savedState, current) {
        if (!savedState || !savedState.playing || !current.playing) return [];

        const elapsed = (Date.now() - savedState.timestamp) / 1000;
        let expected = current.position - (savedState.position || 0);

        // The saved track may be in the queue more than once: take the one that fits
        for (let i = current.currentIndex; i >= 0; i--) {
            const track = current.playlist[i];
            if (i < current.currentIndex) expected += track.duration || 0;
            if (track.id !== savedState.currentTrackId) continue;

            // Durations are whole seconds and starting a track takes a moment
            const tolerance = 5 + 2 * (current.currentIndex - i);
            if (Math.abs(elapsed - expected) <= tolerance) {
                return current.playlist.slice(i, current.currentIndex);
            }
        }

        if (DEBUG()) console.log(`Not played straight through, ${elapsed.toFixed(0)}s passed`);
        return [];
    }

    getScrobbled() {
        try {
            const stored = localStorage.getItem(this.scrobbledKey);
            return stored ? new Set(JSON.parse(stored)) : new Set();
        } catch (e) {
            localStorage.removeItem(this.scrobbledKey);
            return new Set();
        }
    }

    saveScrobbled(scrobbledIds) {
        try {
            localStorage.setItem(this.scrobbledKey, JSON.stringify([...scrobbledIds]));
        } catch (e) {
            console.error('Failed to save scrobbled IDs:', e);
        }
    }

    addScrobbled(id) {
        const scrobbled = this.getScrobbled();
        scrobbled.add(id);
        this.saveScrobbled(scrobbled);
        return scrobbled;
    }

    pruneScrobbled() {
        const scrobbled = this.getScrobbled();
        if (scrobbled.size > 100) {
            const arr = [...scrobbled];
            const keep = new Set(arr.slice(-100));
            this.saveScrobbled(keep);
            return keep;
        }
        return scrobbled;
    }
}
