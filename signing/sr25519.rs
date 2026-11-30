//! 实现钱包sr25519派生、签名和验签的原生FFI接口。 / Realize the native FFI interface of wallet sr25519 derivative, signature and signature verification.

#![allow(unsafe_code)]

use schnorrkel::{
    derive::ChainCode, signing_context, ExpansionMode, MiniSecretKey, PublicKey, SecretKey,
    Signature,
};
use std::panic::{catch_unwind, AssertUnwindSafe};
use zeroize::Zeroizing;

/// 与 Dart 侧 `Sr25519.sign` 一致的签名上下文。 / The signature context consistent with the Dart side `Sr25519.sign`.
const SIGNING_CONTEXT: &[u8] = b"substrate";

pub const CITIZEN_SIGNER_OK: i32 = 0;
pub const CITIZEN_SIGNER_ERR_NULL_ARG: i32 = -1;
pub const CITIZEN_SIGNER_ERR_BAD_KEY: i32 = -2;
pub const CITIZEN_SIGNER_ERR_BAD_SIGNATURE: i32 = -3;
pub const CITIZEN_SIGNER_ERR_VERIFY_FAILED: i32 = -4;
pub const CITIZEN_SIGNER_ERR_PANIC: i32 = -5;

/// 从 32 字节母种子按 `chain_code` 硬派生一层 child mini-secret（32 字节）。 / A layer of child mini-secret (32 bytes) is hard derived from the 32-byte parent seed according to `chain_code`.
///
/// 等价于 Dart 侧 `MiniSecretKey.fromRawKey(seed).expandEd25519()
/// .hardDeriveMiniSecretKey(const <int>[], cc)`；多层派生由调用方按 junction
/// 顺序逐层调用（每层的输入是上一层的输出），与 Dart 循环逐字节一致。
/// Equivalent to Dart's MiniSecretKey.fromRawKey(seed).expandEd25519().hardDeriveMiniSecretKey(const <int>[], cc). For multiple derivation levels, the caller invokes this function for each junction in order, using the previous output as the next input, matching the Dart loop byte for byte.
///
/// # # 安全要求 / Safety
/// `seed`/`chain_code` 须各指向 32 字节可读内存，`out_child` 指向 32 字节可写内存。 / `seed`/`chain_code` must each point to 32 bytes of readable memory, and `out_child` points to 32 bytes of wrable memory.
pub unsafe fn citizen_sr25519_derive_hard(
    seed: *const u8,
    chain_code: *const u8,
    out_child: *mut u8,
) -> i32 {
    if seed.is_null() || chain_code.is_null() || out_child.is_null() {
        return CITIZEN_SIGNER_ERR_NULL_ARG;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let seed_bytes = Zeroizing::new(std::slice::from_raw_parts(seed, 32).to_vec());
        let cc_bytes = std::slice::from_raw_parts(chain_code, 32);

        let Ok(mini) = MiniSecretKey::from_bytes(&seed_bytes) else {
            return CITIZEN_SIGNER_ERR_BAD_KEY;
        };
        let secret: Zeroizing<SecretKey> = Zeroizing::new(mini.expand(ExpansionMode::Ed25519));

        let mut cc = [0u8; 32];
        cc.copy_from_slice(cc_bytes);
        let (child, _) = secret.hard_derive_mini_secret_key(Some(ChainCode(cc)), b"");
        let child_bytes = Zeroizing::new(child.to_bytes());

        std::ptr::copy_nonoverlapping(child_bytes.as_ptr(), out_child, 32);
        CITIZEN_SIGNER_OK
    }))
    .unwrap_or(CITIZEN_SIGNER_ERR_PANIC)
}

/// child mini-secret（32 字节）→ 公钥（32 字节，即 AccountId32）。 / Child mini-secret (32 bytes) → public key (32 bytes, that is, AccountId32).
///
/// 等价于 Dart 侧 `Keyring.sr25519.fromSeed(child).bytes()`。 / Equivalent to Dart side `Keyring.sr25519.fromSeed(child).bytes()`.
///
/// # # 安全要求 / Safety
/// `child` 指向 32 字节可读内存，`out_public` 指向 32 字节可写内存。 / `child` points to 32-byte readable memory, and `out_public` points to 32-byte wrable memory.
pub unsafe fn citizen_sr25519_public_key(child: *const u8, out_public: *mut u8) -> i32 {
    if child.is_null() || out_public.is_null() {
        return CITIZEN_SIGNER_ERR_NULL_ARG;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let child_bytes = Zeroizing::new(std::slice::from_raw_parts(child, 32).to_vec());
        let Ok(mini) = MiniSecretKey::from_bytes(&child_bytes) else {
            return CITIZEN_SIGNER_ERR_BAD_KEY;
        };
        let keypair = Zeroizing::new(mini.expand_to_keypair(ExpansionMode::Ed25519));
        let public = keypair.public.to_bytes();
        std::ptr::copy_nonoverlapping(public.as_ptr(), out_public, 32);
        CITIZEN_SIGNER_OK
    }))
    .unwrap_or(CITIZEN_SIGNER_ERR_PANIC)
}

/// 用 child mini-secret 对 `message` 签名，输出 64 字节签名。 / Use child mini-secret to sign `message` and output a 64-byte signature.
///
/// 等价于 Dart 侧 `Keyring.sr25519.fromSeed(child).sign(message)`。sr25519 签名含 / Equivalent to `Keyring.sr25519.fromSeed(child).sign(message)` on the Dart side. Sr25519 signature contains
/// 随机数，**同一输入两次签名字节不同**（正常），只能靠验签比对，不能比字节。 / Random number, ** the same input two signature bytes are different** (normal), can only be compared by signature verification, not bytes.
///
/// # # 安全要求 / Safety
/// `child` 指向 32 字节可读内存；`message` 指向 `message_len` 字节可读内存 / `child` points to 32-byte readable memory; `message` points to `message_len` byte readable memory
/// （`message_len` 为 0 时允许空指针）；`out_signature` 指向 64 字节可写内存。 / (Empty pointers are allowed when `message_len` is 0); `out_signature` points to 64 bytes of writable memory.
pub unsafe fn citizen_sr25519_sign(
    child: *const u8,
    message: *const u8,
    message_len: usize,
    out_signature: *mut u8,
) -> i32 {
    if child.is_null() || out_signature.is_null() || (message.is_null() && message_len != 0) {
        return CITIZEN_SIGNER_ERR_NULL_ARG;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let child_bytes = Zeroizing::new(std::slice::from_raw_parts(child, 32).to_vec());
        let msg = if message_len == 0 {
            &[][..]
        } else {
            std::slice::from_raw_parts(message, message_len)
        };

        let Ok(mini) = MiniSecretKey::from_bytes(&child_bytes) else {
            return CITIZEN_SIGNER_ERR_BAD_KEY;
        };
        let keypair = Zeroizing::new(mini.expand_to_keypair(ExpansionMode::Ed25519));
        let signature = keypair.sign(signing_context(SIGNING_CONTEXT).bytes(msg));

        let sig_bytes = signature.to_bytes();
        std::ptr::copy_nonoverlapping(sig_bytes.as_ptr(), out_signature, 64);
        CITIZEN_SIGNER_OK
    }))
    .unwrap_or(CITIZEN_SIGNER_ERR_PANIC)
}

/// 验签：公钥（32B）+ 签名（64B）+ 消息。通过返回 [`CITIZEN_SIGNER_OK`]。 / Signature verification: public key (32B) + signature (64B) + message. BY RETURNING [`CITIZEN_SIGNER_OK`].
///
/// # # 安全要求 / Safety
/// `public`/`signature` 分别指向 32/64 字节可读内存；`message` 指向 `message_len` / `public`/`signature` point to 32/64 bytes of readable memory respectively; `message` points to `message_len`
/// 字节可读内存（`message_len` 为 0 时允许空指针）。 / Byte readable memory (empty pointers are allowed when `message_len` is 0).
pub unsafe fn citizen_sr25519_verify(
    public: *const u8,
    signature: *const u8,
    message: *const u8,
    message_len: usize,
) -> i32 {
    if public.is_null() || signature.is_null() || (message.is_null() && message_len != 0) {
        return CITIZEN_SIGNER_ERR_NULL_ARG;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let public_bytes = std::slice::from_raw_parts(public, 32);
        let sig_bytes = std::slice::from_raw_parts(signature, 64);
        let msg = if message_len == 0 {
            &[][..]
        } else {
            std::slice::from_raw_parts(message, message_len)
        };

        let Ok(public_key) = PublicKey::from_bytes(public_bytes) else {
            return CITIZEN_SIGNER_ERR_BAD_KEY;
        };
        let Ok(sig) = Signature::from_bytes(sig_bytes) else {
            return CITIZEN_SIGNER_ERR_BAD_SIGNATURE;
        };
        if public_key
            .verify(signing_context(SIGNING_CONTEXT).bytes(msg), &sig)
            .is_ok()
        {
            CITIZEN_SIGNER_OK
        } else {
            CITIZEN_SIGNER_ERR_VERIFY_FAILED
        }
    }))
    .unwrap_or(CITIZEN_SIGNER_ERR_PANIC)
}

/// 在调用方 cdylib 中生成 4 个 `#[no_mangle] extern "C"` 导出入口。 / Generate 4 `#[no_mangle] extern "C"` export entrances in the caller cdylib.
///
/// **为什么用宏**：`#[no_mangle]` 外壳由宏在各端 cdylib 内就地生成，既保证符号 / **Why use macros**: `#[no_mangle]` The shell is generated by macros in place in cdylib at each end, which ensures that the symbol
/// 一定被导出（不依赖 rlib 符号透传这类链接器行为），又让**逻辑与 FFI 外壳都是 / It must be exported (does not rely on linker behavior such as rlib symbol transmission), and let ** logic and FFI shell are both
/// 单一真源**——不给任何一端留下手抄 FFI 签名、把参数顺序写歪的机会。 / Single true source** - do not leave any end the opportunity to copy the FFI signature by hand and write the parameter order crookedly.
///
/// 落地后用符号检查守住（注意平台差异，用错标志会误判为 0）： / After landing, check and hold with symbols (pay attention to platform differences, using the wrong sign will be misjudged as 0):
/// - Android/ELF：`llvm-nm -D <lib>.so | grep -c citizen_sr25519`
/// - macOS/Mach-O：`llvm-nm -g <lib>.dylib | grep -c citizen_sr25519`
///   均应为 4。 / It should be 4.
#[macro_export]
macro_rules! export_citizen_signer_ffi {
    () => {
        /// 见 [`citizen_signer::citizen_sr25519_derive_hard`]。 / See [`citizen_signer::citizen_sr25519_derive_hard`].
        #[no_mangle]
        pub unsafe extern "C" fn citizen_sr25519_derive_hard(
            seed: *const u8,
            chain_code: *const u8,
            out_child: *mut u8,
        ) -> i32 {
            $crate::sr25519::citizen_sr25519_derive_hard(seed, chain_code, out_child)
        }

        /// 见 [`citizen_signer::citizen_sr25519_public_key`]。 / See [`citizen_signer::citizen_sr25519_public_key`].
        #[no_mangle]
        pub unsafe extern "C" fn citizen_sr25519_public_key(
            child: *const u8,
            out_public: *mut u8,
        ) -> i32 {
            $crate::sr25519::citizen_sr25519_public_key(child, out_public)
        }

        /// 见 [`citizen_signer::citizen_sr25519_sign`]。 / See [`citizen_signer::citizen_sr25519_sign`].
        #[no_mangle]
        pub unsafe extern "C" fn citizen_sr25519_sign(
            child: *const u8,
            message: *const u8,
            message_len: usize,
            out_signature: *mut u8,
        ) -> i32 {
            $crate::sr25519::citizen_sr25519_sign(child, message, message_len, out_signature)
        }

        /// 见 [`citizen_signer::citizen_sr25519_verify`]。 / See [`citizen_signer::citizen_sr25519_verify`].
        #[no_mangle]
        pub unsafe extern "C" fn citizen_sr25519_verify(
            public: *const u8,
            signature: *const u8,
            message: *const u8,
            message_len: usize,
        ) -> i32 {
            $crate::sr25519::citizen_sr25519_verify(public, signature, message, message_len)
        }
    };
}

#[cfg(test)]
mod tests {
    use super::*;

    /// 派生确定性：同一 (seed, chain_code) 恒得同一 child。 / Derived certainty: the same (seed, chain_code) always obtains the same child.
    #[test]
    fn hard_derive_is_deterministic() {
        let seed = [7u8; 32];
        let cc = [3u8; 32];
        let mut a = [0u8; 32];
        let mut b = [0u8; 32];
        unsafe {
            assert_eq!(
                citizen_sr25519_derive_hard(seed.as_ptr(), cc.as_ptr(), a.as_mut_ptr()),
                CITIZEN_SIGNER_OK
            );
            assert_eq!(
                citizen_sr25519_derive_hard(seed.as_ptr(), cc.as_ptr(), b.as_mut_ptr()),
                CITIZEN_SIGNER_OK
            );
        }
        assert_eq!(a, b);
        assert_ne!(a, seed, "child 不应等于母种子");
    }

    /// 签名 → 验签闭环，且换消息/换公钥必须验不过。 / Signature → signature verification closed loop, and changing the message/public key must not be verified.
    #[test]
    fn sign_then_verify_roundtrip() {
        let child = [9u8; 32];
        let msg = b"gmb-native-signer";
        let mut public = [0u8; 32];
        let mut sig = [0u8; 64];
        unsafe {
            assert_eq!(
                citizen_sr25519_public_key(child.as_ptr(), public.as_mut_ptr()),
                CITIZEN_SIGNER_OK
            );
            assert_eq!(
                citizen_sr25519_sign(child.as_ptr(), msg.as_ptr(), msg.len(), sig.as_mut_ptr()),
                CITIZEN_SIGNER_OK
            );
            assert_eq!(
                citizen_sr25519_verify(public.as_ptr(), sig.as_ptr(), msg.as_ptr(), msg.len()),
                CITIZEN_SIGNER_OK
            );
            let other = b"tampered";
            assert_eq!(
                citizen_sr25519_verify(public.as_ptr(), sig.as_ptr(), other.as_ptr(), other.len()),
                CITIZEN_SIGNER_ERR_VERIFY_FAILED
            );
        }
    }

    /// 空指针一律拒绝，绝不解引用。 / All empty pointers are rejected and never quoted.
    #[test]
    fn null_arguments_are_rejected() {
        let buf = [0u8; 64];
        unsafe {
            assert_eq!(
                citizen_sr25519_derive_hard(
                    std::ptr::null(),
                    buf.as_ptr(),
                    buf.as_ptr() as *mut u8
                ),
                CITIZEN_SIGNER_ERR_NULL_ARG
            );
            assert_eq!(
                citizen_sr25519_sign(std::ptr::null(), buf.as_ptr(), 1, buf.as_ptr() as *mut u8),
                CITIZEN_SIGNER_ERR_NULL_ARG
            );
            assert_eq!(
                citizen_sr25519_verify(buf.as_ptr(), std::ptr::null(), buf.as_ptr(), 1),
                CITIZEN_SIGNER_ERR_NULL_ARG
            );
        }
    }
}
