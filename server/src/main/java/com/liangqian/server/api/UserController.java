package com.liangqian.server.api;

import com.liangqian.server.pojo.req.ChangePasswordReq;
import com.liangqian.server.pojo.req.DeleteAccountReq;
import com.liangqian.server.pojo.req.UpdateProfileReq;
import com.liangqian.server.pojo.resp.ApiResponse;
import com.liangqian.server.pojo.resp.AuthSessionResp;
import com.liangqian.server.pojo.resp.UserProfileResp;
import com.liangqian.server.service.UserService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 当前用户资料与账号安全控制器
 * <p>
 * 所有接口均需携带有效 Bearer JWT，严格遵循经典 4 动词 RESTful 风格。
 */
@RestController
@RequestMapping("/api/v1/users")
@Tag(name = "用户资料与账号安全", description = "当前用户资料读写、登录态修改密码与账号永久注销")
public class UserController {

    /**
     * 当前用户资料与账号安全服务
     */
    private final UserService userService;

    /**
     * 构造当前用户控制器
     *
     * @param userService 当前用户资料与账号安全服务
     */
    public UserController(UserService userService) {
        this.userService = userService;
    }

    /**
     * 获取当前登录用户资料
     *
     * @return 当前用户资料响应信封
     */
    @GetMapping("/me")
    @Operation(summary = "获取当前用户资料", description = "返回当前活跃用户的昵称、简介、性别、头像、令牌版本、密码态与时间信息")
    public ApiResponse<UserProfileResp> getCurrentProfile() {
        return ApiResponse.ok(userService.getCurrentProfile());
    }

    /**
     * 更新当前登录用户资料
     *
     * @param req 更新资料请求体
     * @return 更新后的用户资料响应信封
     */
    @PutMapping("/me")
    @Operation(summary = "更新当前用户资料", description = "按 Unicode 码点硬上限清洗校验昵称与简介，并校验头像媒体资源归属当前用户")
    public ApiResponse<UserProfileResp> updateCurrentProfile(@Valid @RequestBody UpdateProfileReq req) {
        return ApiResponse.ok(userService.updateCurrentProfile(req));
    }

    /**
     * 登录态修改密码
     *
     * @param req 修改密码请求体
     * @return 认证会话响应信封
     */
    @PutMapping("/me/password")
    @Operation(summary = "登录态修改密码", description = "支持原密码或邮箱验证码两种验证方式，成功后递增令牌版本并换发新令牌")
    public ApiResponse<AuthSessionResp> changePassword(@Valid @RequestBody ChangePasswordReq req) {
        return ApiResponse.ok(userService.changePassword(req));
    }

    /**
     * 永久注销当前账号
     *
     * @param req 注销账号请求体
     * @return 成功响应信封
     */
    @DeleteMapping("/me")
    @Operation(summary = "永久注销账号", description = "校验共享账本所有权与注销验证码后脱敏昵称、释放邮箱并立即失效旧令牌")
    public ApiResponse<Void> deleteCurrentAccount(@Valid @RequestBody DeleteAccountReq req) {
        userService.deleteCurrentAccount(req);
        return ApiResponse.ok();
    }
}
