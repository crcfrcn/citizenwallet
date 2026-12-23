//! 公民钱包离线签名库：密码学复用mldsa，二维码传输只调用公共协议核心。 / CitizenWallet offline signature library: cryptography reuses mldsa, QR code transmission only calls the public protocol core.

mod sr25519;

export_citizen_signer_ffi!();
qr_protocol::export_transport!(wallet_qr_open, wallet_qr_step, wallet_qr_close);

// 只有钱包的 Dart 加载器使用这八个 C 符号。指针与缓冲区只在本层处理，签名协议归 Runtime。
mod mldsa {
    use runtime::extrinsic::{review_message, signature_parts, AccountAlgorithm, MLDSA65_ALGORITHM, SR25519_ALGORITHM};
    use runtime::mldsa::{account_id, encode_pq_signature, public_key, sign_with_public, verify, PublicKey, Signature, PUBLIC_KEY_BYTES, SIGNATURE_BYTES, SIGNATURE_ENVELOPE_BYTES};
    use core::{ptr, slice};

    #[no_mangle]
    pub extern "C" fn gmb_mldsa_default_algorithm() -> u8 {
        AccountAlgorithm::default() as u8
    }
    fn guarded(body: impl FnOnce() -> Result<(), &'static str>) -> i32 {
        std::panic::catch_unwind(std::panic::AssertUnwindSafe(body)).map_or(-1, |result| {
            if result.is_ok() {
                0
            } else {
                -1
            }
        })
    }
    unsafe fn input<'a>(
        bytes: *const u8,
        length: usize,
        bound: usize,
    ) -> Result<&'a [u8], &'static str> {
        if length > bound || (length > 0 && bytes.is_null()) {
            return Err("invalid input");
        }
        Ok(if length == 0 {
            &[]
        } else {
            unsafe { slice::from_raw_parts(bytes, length) }
        })
    }
    /// 调用方须提供可读的 32 字节种子及可写的 1952 字节输出缓冲区。 / The caller must provide a readable 32-byte seed and a writable 1952-byte output buffer.
    /// # Safety
    /// 种子可读 32 字节，输出可写 PUBLIC_KEY_BYTES 字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_public_key(child: *const u8, out: *mut u8) -> i32 {
        guarded(|| {
            if out.is_null() {
                return Err("missing output");
            }
            let child: &[u8; 32] = unsafe { input(child, 32, 32)? }
                .try_into()
                .map_err(|_| "seed length")?;
            let public = public_key(child);
            unsafe { ptr::copy_nonoverlapping(public.0.as_ptr(), out, PUBLIC_KEY_BYTES) };
            Ok(())
        })
    }
    /// 调用方须提供容纳 1952 字节公钥与 3309 字节签名的输出缓冲区。 / The caller must provide an output buffer containing 1952 bytes of public key and 3309 bytes of signatures.
    /// # Safety
    /// 种子可读 32 字节，消息可读 length 字节，两个输出须互不重叠。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_sign(
        child: *const u8,
        message: *const u8,
        length: usize,
        public_out: *mut u8,
        signature_out: *mut u8,
    ) -> i32 {
        guarded(|| {
            if public_out.is_null() || signature_out.is_null() {
                return Err("missing output");
            }
            let child: &[u8; 32] = unsafe { input(child, 32, 32)? }
                .try_into()
                .map_err(|_| "seed length")?;
            let message = unsafe { input(message, length, 16 * 1024 * 1024)? };
            let (public, signature) = sign_with_public(child, message)?;
            unsafe {
                ptr::copy_nonoverlapping(public.0.as_ptr(), public_out, PUBLIC_KEY_BYTES);
                ptr::copy_nonoverlapping(signature.0.as_ptr(), signature_out, SIGNATURE_BYTES);
            }
            Ok(())
        })
    }
    /// 调用方提供固定长度公钥、签名及可写的完整信封缓冲区。 / The caller provides a fixed-length public key, signature and a writeable full envelope buffer.
    /// # Safety
    /// 公钥和签名输入须完整，输出须可写 SIGNATURE_ENVELOPE_BYTES 字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_signature_encode(
        public: *const u8,
        signature: *const u8,
        out: *mut u8,
    ) -> i32 {
        guarded(|| {
            if out.is_null() {
                return Err("缺少签名信封输出");
            }
            let public = PublicKey(
                unsafe { input(public, PUBLIC_KEY_BYTES, PUBLIC_KEY_BYTES)? }
                    .try_into()
                    .map_err(|_| "公钥长度无效")?,
            );
            let signature = Signature(
                unsafe { input(signature, SIGNATURE_BYTES, SIGNATURE_BYTES)? }
                    .try_into()
                    .map_err(|_| "签名长度无效")?,
            );
            let wire = encode_pq_signature(&public, &signature);
            unsafe { ptr::copy_nonoverlapping(wire.as_ptr(), out, wire.len()) };
            Ok(())
        })
    }

    /// 输出缓冲区分别容纳最大公钥和签名，算法编号决定各输出的有效长度。 / The output buffer accommodates the maximum public key and signature respectively, and the algorithm number determines the effective length of each output.
    /// # Safety
    /// 输入可读 length 字节，三个输出各自独立，算法编号占一个字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_signature_decode(
        wire: *const u8,
        length: usize,
        public_out: *mut u8,
        signature_out: *mut u8,
        algorithm_out: *mut u8,
    ) -> i32 {
        guarded(|| {
            if public_out.is_null() || signature_out.is_null() || algorithm_out.is_null() {
                return Err("缺少签名解码输出");
            }
            let (public, signature) =
                signature_parts(unsafe { input(wire, length, SIGNATURE_ENVELOPE_BYTES)? })?;
            if let Some(public) = public {
                unsafe { ptr::copy_nonoverlapping(public.as_ptr(), public_out, public.len()) };
            }
            unsafe {
                ptr::copy_nonoverlapping(signature.as_ptr(), signature_out, signature.len());
                ptr::write(
                    algorithm_out,
                    if public.is_some() {
                        MLDSA65_ALGORITHM
                    } else {
                        SR25519_ALGORITHM
                    },
                );
            }
            Ok(())
        })
    }

    /// # Safety
    /// 公钥可读 PUBLIC_KEY_BYTES 字节，账户输出可写 32 字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_account_id(public: *const u8, out: *mut u8) -> i32 {
        guarded(|| {
            if out.is_null() {
                return Err("missing output");
            }
            let public = PublicKey(
                unsafe { input(public, PUBLIC_KEY_BYTES, PUBLIC_KEY_BYTES)? }
                    .try_into()
                    .map_err(|_| "public length")?,
            );
            unsafe { ptr::copy_nonoverlapping(account_id(&public).as_ptr(), out, 32) };
            Ok(())
        })
    }
    /// # Safety
    /// 输入公钥与签名长度固定，消息须可读 length 字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_verify(
        public: *const u8,
        signature: *const u8,
        message: *const u8,
        length: usize,
    ) -> i32 {
        guarded(|| {
            let public = PublicKey(
                unsafe { input(public, PUBLIC_KEY_BYTES, PUBLIC_KEY_BYTES)? }
                    .try_into()
                    .map_err(|_| "public length")?,
            );
            let signature = Signature(
                unsafe { input(signature, SIGNATURE_BYTES, SIGNATURE_BYTES)? }
                    .try_into()
                    .map_err(|_| "signature length")?,
            );
            if !verify(
                &public,
                unsafe { input(message, length, 16 * 1024 * 1024)? },
                &signature,
            ) {
                return Err("bad signature");
            }
            Ok(())
        })
    }
    /// # Safety
    /// 账户可读 32 字节，审阅原文可读 length 字节，输出可写 32 字节。输入在调用期间保持有效，不得与输出重叠。
    #[no_mangle]
    pub unsafe extern "C" fn gmb_mldsa_review_message(
        account: *const u8,
        review: *const u8,
        length: usize,
        out: *mut u8,
    ) -> i32 {
        guarded(|| {
            if out.is_null() {
                return Err("missing output");
            }
            let account = unsafe { input(account, 32, 32)? }
                .try_into()
                .map_err(|_| "account length")?;
            let message =
                review_message(account, unsafe { input(review, length, 16 * 1024 * 1024)? });
            unsafe { ptr::copy_nonoverlapping(message.as_ptr(), out, 32) };
            Ok(())
        })
    }

    #[test]
    fn native_envelope_and_review_match_runtime() {
        let key = public_key(&[7; 32]);
        let sig = Signature([5; SIGNATURE_BYTES]);
        let mut wire = [0; SIGNATURE_ENVELOPE_BYTES];
        let mut public = [0; PUBLIC_KEY_BYTES];
        let mut signature = [0; SIGNATURE_BYTES];
        let mut algorithm = 0;
        let mut account = [0; 32];
        let mut digest = [0; 32];
        assert_eq!(gmb_mldsa_default_algorithm(), AccountAlgorithm::default() as u8);
        // 全部输入、输出独立分配，长度与 Dart 声明一致。
        unsafe {
            assert_eq!(gmb_mldsa_signature_encode(key.0.as_ptr(), sig.0.as_ptr(), wire.as_mut_ptr()), 0);
            assert_eq!(wire.as_slice(), encode_pq_signature(&key, &sig));
            assert_eq!(gmb_mldsa_signature_decode(wire.as_ptr(), wire.len() - 1, public.as_mut_ptr(), signature.as_mut_ptr(), &mut algorithm), -1);
            assert_eq!(gmb_mldsa_signature_decode(wire.as_ptr(), wire.len(), public.as_mut_ptr(), signature.as_mut_ptr(), &mut algorithm), 0);
            assert_eq!((algorithm, public, signature), (MLDSA65_ALGORITHM, key.0, sig.0));
            assert_eq!(gmb_mldsa_account_id(public.as_ptr(), account.as_mut_ptr()), 0);
            assert_eq!(account, account_id(&key));
            assert_eq!(gmb_mldsa_review_message(account.as_ptr(), wire.as_ptr(), wire.len(), digest.as_mut_ptr()), 0);
            assert_eq!(digest, review_message(&account, &wire));
        }
    }

    #[test]
    fn native_abi_matches_shared_crypto_and_rejects_null_outputs() {
        let child = [7; 32];
        let mut public = [0u8; PUBLIC_KEY_BYTES];
        let mut signature = [0u8; SIGNATURE_BYTES];
        let message = b"native signer interoperability";
        unsafe {
            assert_eq!(
                gmb_mldsa_public_key(child.as_ptr(), core::ptr::null_mut()),
                -1
            );
            assert_eq!(
                gmb_mldsa_sign(
                    child.as_ptr(),
                    message.as_ptr(),
                    message.len(),
                    public.as_mut_ptr(),
                    signature.as_mut_ptr()
                ),
                0
            );
            assert_eq!(PublicKey(public), public_key(&child));
            assert!(verify(
                &PublicKey(public),
                message,
                &Signature(signature)
            ));
            signature[0] ^= 1;
            assert_eq!(
                gmb_mldsa_verify(
                    public.as_ptr(),
                    signature.as_ptr(),
                    message.as_ptr(),
                    message.len()
                ),
                -1
            );
        }
    }
}
